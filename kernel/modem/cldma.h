/* SPDX-License-Identifier: GPL-2.0-only */
struct cldma;

struct cldma *cldma_probe(struct device *dev, void __iomem *infra, int irq);
void cldma_remove(struct cldma *c);
void cldma_start(struct cldma *c);	/* the modem runs */
void cldma_stop(struct cldma *c);
void cldma_reset(struct cldma *c);
void cldma_link(struct cldma *c, u8 id);	/* which of the modem's connections wwan0 sends to */
void cldma_resume(struct cldma *c);	/* after the phone slept */
