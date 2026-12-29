// SPDX-License-Identifier: GPL-2.0-only
/*
 * The modem's fast data link (CLDMA) of the POCO C65 and its network interface, wwan0.
 *
 * One ring of descriptors in each direction carries bare IP packets. A number in the
 * descriptor (sending) or in front of the packet (receiving) says which of the modem's
 * connections it belongs to. There is one at a time, but it gets a new number each time,
 * so the phone-modem daemon writes that to the file "link".
 *
 * Registers and order follow Xiaomi's 4.19 kernel (eccci/hif/ccci_hif_cldma.c).
 */
#include <linux/dma-mapping.h>
#include <linux/etherdevice.h>
#include <linux/if_arp.h>
#include <linux/interrupt.h>
#include <linux/io.h>
#include <linux/ip.h>
#include <linux/netdevice.h>
#include <linux/platform_device.h>
#include "cldma.h"

#define NTX		256
#define NRX		256
#define RX_SIZE		3584		/* told to the modem in its features as well */

/* always powered part */
#define AO_UL_START_BK	0x004
#define AO_SO_CFG	0x400
#define AO_SO_START	0x404
#define AO_SO_START_HI	0x40c
#define AO_SO_STATUS	0x414
#define AO_DL_MTU	0x418
#define AO_RX_MASK	0x800
#define AO_RX_MASK_CLR	0x804
#define AO_RX_MASK_SET	0x808
/* part that loses its settings when the phone sleeps */
#define UL_START	0x000
#define UL_START_HI	0x010
#define UL_STATUS	0x028
#define UL_START_CMD	0x030
#define UL_RESUME_CMD	0x034
#define UL_STOP_CMD	0x038
#define SO_START_CMD	0x404
#define SO_RESUME_CMD	0x408
#define SO_STOP_CMD	0x40c
#define TX_STATUS	0x800
#define TX_MASK		0x804
#define TX_MASK_CLR	0x808
#define TX_MASK_SET	0x80c
#define L3TX_STATUS	0x810		/* two registers each */
#define L3TX_MASK_CLR	0x820
#define L3TX_MASK_SET	0x828
#define RX_STATUS	0x830
#define L3RX_STATUS	0x838
#define L3RX_MASK_CLR	0x848
#define L3RX_MASK_SET	0x850
#define IP_BUSY		0x860

#define TX_DONE		BIT(0)
#define TX_EMPTY	BIT(4)
#define TX_ERROR	BIT(8)
#define TX_ALL		(TX_DONE | TX_EMPTY | TX_ERROR)
/* the receive status has a byte per kind, the mask a bit per kind */
#define RX_DONE		BIT(0)
#define RX_EMPTY	BIT(8)
#define RX_ERROR	BIT(16)
#define RX_MASK_ALL	7

#define HWO		BIT(0)		/* the hardware owns the descriptor */
#define IOC		BIT(7)

struct tgpd {
	u8 flags, check, msb, link;
	__le32 next, data;
	__le16 len, psn;
};

struct rgpd {
	u8 flags, check;
	__le16 room;
	__le32 next, data;
	__le16 len;
	u8 msb, pad;
};

struct cldma {
	struct device *dev;
	void __iomem *ao, *pd, *infra;
	int irq;
	spinlock_t lock;		/* registers and the sending side */
	bool on, tx_started;
	struct tgpd *tx;
	struct rgpd *rx;
	dma_addr_t tx_dma, rx_dma;
	struct sk_buff *tx_skb[NTX];
	dma_addr_t tx_map[NTX];
	void *rx_buf[NRX];
	dma_addr_t rx_map[NRX];
	unsigned int head, tail, rx_pos;	/* head and tail run freely */
	struct net_device *napi_dev;
	struct napi_struct napi;
	struct net_device *net;
	u8 link;
};

/* ---------------------------------------------------------------- registers */

/* of the two mask registers the other one must be cleared by hand on this generation */
static void rx_mask(struct cldma *c, bool on)
{
	u32 reg = on ? AO_RX_MASK_SET : AO_RX_MASK_CLR, other = on ? AO_RX_MASK_CLR : AO_RX_MASK_SET;

	writel(readl(c->ao + other) & ~RX_MASK_ALL, c->ao + other);
	writel(RX_MASK_ALL, c->ao + reg);
}

static void masks(struct cldma *c, bool on)
{
	writel(TX_ALL, c->pd + (on ? TX_MASK_SET : TX_MASK_CLR));
	rx_mask(c, on);
	readl(c->ao + AO_RX_MASK);
}

static void level3(struct cldma *c, bool on)
{
	int i;

	for (i = 0; i < 8; i += 4) {
		writel(~0, c->pd + (on ? L3TX_MASK_CLR : L3TX_MASK_SET) + i);
		writel(~0, c->pd + (on ? L3RX_MASK_CLR : L3RX_MASK_SET) + i);
	}
}

static void set_tx_start(struct cldma *c, u32 addr)
{
	int i;

	/* only the first of the four queues is used; the others point to the same idle ring */
	for (i = 0; i < 4; i++) {
		writel(addr, c->pd + UL_START + i * 4);
		writel(addr, c->ao + AO_UL_START_BK + i * 4);
	}
	writel(0, c->pd + UL_START_HI);
	writel(0, c->ao + AO_UL_START_BK + 16);
}

static void rx_kick(struct cldma *c)
{
	if (!(readl(c->ao + AO_SO_STATUS) & 1)) {
		writel(1, c->pd + SO_RESUME_CMD);
		readl(c->pd + SO_RESUME_CMD);
	}
}

static void tx_kick(struct cldma *c)
{
	if (!c->tx_started) {
		writel(1, c->pd + UL_START_CMD);
		c->tx_started = true;
	} else if (!(readl(c->pd + UL_STATUS) & 1)) {
		writel(1, c->pd + UL_RESUME_CMD);
	}
	readl(c->pd + UL_START_CMD);
}

/* ---------------------------------------------------------------- packets */

static void tx_free(struct cldma *c, bool all)
{
	unsigned long flags;
	bool wake = false;

	spin_lock_irqsave(&c->lock, flags);
	while (c->tail != c->head) {
		unsigned int i = c->tail % NTX;
		struct sk_buff *skb = c->tx_skb[i];

		if (!all && READ_ONCE(c->tx[i].flags) & HWO)
			break;
		c->tx[i].flags = IOC;
		dma_unmap_single(c->dev, c->tx_map[i], skb->len, DMA_TO_DEVICE);
		skb->dev->stats.tx_packets += !all;
		skb->dev->stats.tx_bytes += all ? 0 : skb->len;
		dev_consume_skb_any(skb);
		c->tx_skb[i] = NULL;
		c->tail++;
		wake = true;
	}
	if (c->on && c->tail != c->head)
		tx_kick(c);
	spin_unlock_irqrestore(&c->lock, flags);
	if (wake && netif_running(c->net))
		netif_wake_queue(c->net);
}

static netdev_tx_t link_xmit(struct sk_buff *skb, struct net_device *dev)
{
	struct cldma *c = *(struct cldma **)netdev_priv(dev);
	unsigned long flags;
	unsigned int i;
	dma_addr_t map;

	map = dma_map_single(c->dev, skb->data, skb->len, DMA_TO_DEVICE);
	if (dma_mapping_error(c->dev, map))
		goto drop;
	spin_lock_irqsave(&c->lock, flags);
	if (!c->on || c->head - c->tail == NTX) {
		spin_unlock_irqrestore(&c->lock, flags);
		dma_unmap_single(c->dev, map, skb->len, DMA_TO_DEVICE);
		goto drop;
	}
	i = c->head++ % NTX;
	c->tx_skb[i] = skb;
	c->tx_map[i] = map;
	c->tx[i].data = cpu_to_le32(map);
	c->tx[i].len = cpu_to_le16(skb->len);
	c->tx[i].psn = 0;
	c->tx[i].link = c->link;
	dma_wmb();
	WRITE_ONCE(c->tx[i].flags, IOC | HWO);
	wmb();
	tx_kick(c);
	if (c->head - c->tail == NTX)
		netif_stop_queue(dev);
	spin_unlock_irqrestore(&c->lock, flags);
	return NETDEV_TX_OK;
drop:
	dev->stats.tx_dropped++;
	dev_kfree_skb_any(skb);
	return NETDEV_TX_OK;
}

static void rx_packet(struct cldma *c, const u8 *p, unsigned int len)
{
	struct net_device *dev = c->net;
	struct sk_buff *skb;

	/* 4 bytes in front: counter, flow, connection */
	if (!netif_running(dev) || len <= 4 || (p[3] & 0x1f) != c->link) {
		dev->stats.rx_dropped++;
		return;
	}
	p += 4;
	len -= 4;
	skb = napi_alloc_skb(&c->napi, len);
	if (!skb) {
		dev->stats.rx_dropped++;
		return;
	}
	skb_put_data(skb, p, len);
	skb->dev = dev;
	skb_reset_mac_header(skb);
	skb->protocol = p[0] >> 4 == 6 ? htons(ETH_P_IPV6) : htons(ETH_P_IP);
	dev->stats.rx_packets++;
	dev->stats.rx_bytes += len;
	napi_gro_receive(&c->napi, skb);
}

static int cldma_poll(struct napi_struct *napi, int budget)
{
	struct cldma *c = container_of(napi, struct cldma, napi);
	unsigned long flags;
	int n = 0;

	writel(readl(c->pd + TX_STATUS), c->pd + TX_STATUS);
	writel(readl(c->pd + RX_STATUS), c->pd + RX_STATUS);
	writel(readl(c->pd + IP_BUSY), c->pd + IP_BUSY);
	mb();	/* what finishes after this rings again */
	tx_free(c, false);
	while (n < budget) {
		struct rgpd *g = &c->rx[c->rx_pos];
		unsigned int len;

		if (READ_ONCE(g->flags) & HWO)
			break;
		dma_rmb();
		len = min_t(unsigned int, le16_to_cpu(g->len), RX_SIZE);
		dma_sync_single_for_cpu(c->dev, c->rx_map[c->rx_pos], RX_SIZE, DMA_FROM_DEVICE);
		rx_packet(c, c->rx_buf[c->rx_pos], len);
		dma_sync_single_for_device(c->dev, c->rx_map[c->rx_pos], RX_SIZE, DMA_FROM_DEVICE);
		g->len = 0;
		dma_wmb();
		WRITE_ONCE(g->flags, IOC | HWO);
		c->rx_pos = (c->rx_pos + 1) % NRX;
		n++;
	}
	wmb();
	spin_lock_irqsave(&c->lock, flags);
	if (c->on)
		rx_kick(c);
	spin_unlock_irqrestore(&c->lock, flags);
	/* not under the lock: this hands packets up, and the answer to one is sent from in here */
	if (n < budget && napi_complete_done(napi, n)) {
		spin_lock_irqsave(&c->lock, flags);
		if (c->on)
			masks(c, false);
		spin_unlock_irqrestore(&c->lock, flags);
	}
	return n;
}

static irqreturn_t cldma_irq(int irq, void *data)
{
	struct cldma *c = data;
	u32 tx = readl(c->pd + TX_STATUS), rx = readl(c->pd + RX_STATUS);

	if (tx & TX_ERROR || rx & RX_ERROR)
		dev_err_ratelimited(c->dev, "data link error: %x %x, %x %x\n", tx, readl(c->pd + L3TX_STATUS), rx, readl(c->pd + L3RX_STATUS));
	spin_lock(&c->lock);
	masks(c, true);
	spin_unlock(&c->lock);
	napi_schedule(&c->napi);
	return IRQ_HANDLED;
}

/* ---------------------------------------------------------------- start and stop */

void cldma_reset(struct cldma *c)
{
	writel(BIT(6), c->infra + 0x140);
	writel(BIT(6), c->infra + 0x144);
	writel(BIT(2), c->infra + 0x150);
	writel(BIT(2), c->infra + 0x154);
	writel(readl(c->infra + 0xc00) | BIT(1), c->infra + 0xc00);
}

static void quiet(struct cldma *c)
{
	int i;

	for (i = 0; i < 8; i += 4) {
		writel(~0, c->pd + L3TX_STATUS + i);
		writel(~0, c->pd + L3RX_STATUS + i);
	}
	writel(~0, c->pd + TX_STATUS);
	writel(~0, c->pd + RX_STATUS);
	masks(c, true);
	level3(c, false);
}

void cldma_start(struct cldma *c)
{
	unsigned long flags;
	int i;

	for (i = 0; i < NRX; i++) {
		c->rx[i].len = 0;
		c->rx[i].flags = IOC | HWO;
	}
	c->head = c->tail = c->rx_pos = 0;
	c->tx_started = false;
	cldma_reset(c);
	writel(RX_SIZE, c->ao + AO_DL_MTU);
	writel(readl(c->ao + AO_SO_CFG) | 1, c->ao + AO_SO_CFG);
	enable_irq(c->irq);
	spin_lock_irqsave(&c->lock, flags);
	set_tx_start(c, c->tx_dma);
	writel(c->rx_dma, c->ao + AO_SO_START);
	writel(0, c->ao + AO_SO_START_HI);
	wmb();
	writel(1, c->pd + SO_START_CMD);
	readl(c->pd + SO_START_CMD);
	c->on = true;
	masks(c, false);
	level3(c, true);
	spin_unlock_irqrestore(&c->lock, flags);
	dev_info(c->dev, "data link: config %x, receiving %x\n", readl(c->ao + AO_SO_CFG), readl(c->ao + AO_SO_STATUS));
	netif_carrier_on(c->net);
}

void cldma_stop(struct cldma *c)
{
	unsigned long flags;

	if (!c->on)
		return;
	netif_carrier_off(c->net);
	spin_lock_irqsave(&c->lock, flags);
	c->on = false;
	writel(0xf, c->pd + UL_STOP_CMD);
	readl(c->pd + UL_STOP_CMD);
	writel(0xf, c->pd + SO_STOP_CMD);
	readl(c->pd + SO_STOP_CMD);
	quiet(c);
	spin_unlock_irqrestore(&c->lock, flags);
	disable_irq(c->irq);
	napi_synchronize(&c->napi);
	tx_free(c, true);
}

void cldma_link(struct cldma *c, u8 id)
{
	WRITE_ONCE(c->link, id);
}

void cldma_resume(struct cldma *c)
{
	unsigned long flags;

	if (!c->on)
		return;
	tx_free(c, false);
	spin_lock_irqsave(&c->lock, flags);
	if (!readl(c->pd + UL_START)) {		/* it was off meanwhile */
		set_tx_start(c, c->tx_dma + c->tail % NTX * sizeof(*c->tx));
		c->tx_started = false;
		writel(TX_ALL, c->pd + TX_MASK_CLR);
		level3(c, true);
		if (c->head != c->tail)
			tx_kick(c);
	}
	rx_kick(c);
	spin_unlock_irqrestore(&c->lock, flags);
}

/* ---------------------------------------------------------------- set up */

static const struct net_device_ops link_ops = {
	.ndo_start_xmit = link_xmit,
};

static void link_setup(struct net_device *dev)
{
	dev->netdev_ops = &link_ops;
	dev->type = ARPHRD_NONE;
	dev->flags = IFF_POINTOPOINT | IFF_NOARP;
	dev->mtu = 1500;
	dev->min_mtu = 576;
	dev->max_mtu = RX_SIZE - 16;
	dev->tx_queue_len = 1000;
	dev->needs_free_netdev = false;
}

static void rings_free(struct cldma *c)
{
	int i;

	for (i = 0; i < NRX && c->rx_buf[i]; i++) {
		dma_unmap_single(c->dev, c->rx_map[i], RX_SIZE, DMA_FROM_DEVICE);
		free_page((unsigned long)c->rx_buf[i]);
	}
}

static int rings_alloc(struct cldma *c)
{
	int i;

	c->tx = dmam_alloc_coherent(c->dev, NTX * sizeof(*c->tx), &c->tx_dma, GFP_KERNEL);
	c->rx = dmam_alloc_coherent(c->dev, NRX * sizeof(*c->rx), &c->rx_dma, GFP_KERNEL);
	if (!c->tx || !c->rx)
		return -ENOMEM;
	for (i = 0; i < NTX; i++) {
		c->tx[i].flags = IOC;
		c->tx[i].next = cpu_to_le32(c->tx_dma + (i + 1) % NTX * sizeof(*c->tx));
	}
	for (i = 0; i < NRX; i++) {
		void *p = (void *)__get_free_page(GFP_KERNEL | GFP_DMA32);

		if (!p)
			return -ENOMEM;
		c->rx_map[i] = dma_map_single(c->dev, p, RX_SIZE, DMA_FROM_DEVICE);
		if (dma_mapping_error(c->dev, c->rx_map[i])) {
			free_page((unsigned long)p);
			return -ENOMEM;
		}
		c->rx_buf[i] = p;
		c->rx[i].room = cpu_to_le16(RX_SIZE);
		c->rx[i].data = cpu_to_le32(c->rx_map[i]);
		c->rx[i].next = cpu_to_le32(c->rx_dma + (i + 1) % NRX * sizeof(*c->rx));
	}
	return 0;
}

struct cldma *cldma_probe(struct device *dev, void __iomem *infra, int irq)
{
	struct cldma *c = devm_kzalloc(dev, sizeof(*c), GFP_KERNEL);
	struct net_device *n;
	int ret;

	BUILD_BUG_ON(sizeof(struct tgpd) != 16 || sizeof(struct rgpd) != 16);
	if (!c)
		return ERR_PTR(-ENOMEM);
	c->dev = dev;
	c->infra = infra;
	c->irq = irq;
	spin_lock_init(&c->lock);
	c->ao = devm_ioremap(dev, 0x10014000, 0x1000);
	c->pd = devm_ioremap(dev, 0x1021b000, 0x1000);
	if (!c->ao || !c->pd)
		return ERR_PTR(-ENOMEM);
	ret = dma_set_mask_and_coherent(dev, DMA_BIT_MASK(32));
	if (ret)
		return ERR_PTR(ret);
	ret = rings_alloc(c);
	if (ret)
		goto rings;
	ret = -ENOMEM;
	c->napi_dev = alloc_netdev_dummy(0);
	if (!c->napi_dev)
		goto rings;
	netif_napi_add(c->napi_dev, &c->napi, cldma_poll);
	napi_enable(&c->napi);
	ret = devm_request_irq(dev, irq, cldma_irq, IRQF_NO_AUTOEN, "gust-modem-data", c);
	if (ret)
		goto napi;
	ret = -ENOMEM;
	n = c->net = alloc_netdev(sizeof(struct cldma *), "wwan%d", NET_NAME_ENUM, link_setup);
	if (!n)
		goto irq;
	*(struct cldma **)netdev_priv(n) = c;
	SET_NETDEV_DEV(n, dev);
	netif_carrier_off(n);
	ret = register_netdev(n);
	if (ret)
		goto net;
	return c;
net:
	free_netdev(n);
irq:
	devm_free_irq(dev, irq, c);
napi:
	napi_disable(&c->napi);
	netif_napi_del(&c->napi);
	free_netdev(c->napi_dev);
rings:
	rings_free(c);
	return ERR_PTR(ret);
}

/* the modem is off by now */
void cldma_remove(struct cldma *c)
{
	unregister_netdev(c->net);
	devm_free_irq(c->dev, c->irq, c);
	free_netdev(c->net);
	napi_disable(&c->napi);
	netif_napi_del(&c->napi);
	free_netdev(c->napi_dev);
	rings_free(c);
}
