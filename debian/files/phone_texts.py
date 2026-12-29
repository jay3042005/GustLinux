"""Text messages of phone-modem: coding them for the modem (3GPP 23.040) and keeping them."""
import contextlib, datetime, math, os, pwd, re, sqlite3, time

DB = "/var/lib/phone-messages/messages.db"

GSM7 = "@£$¥èéùìòÇ\nØø\rÅåΔ_ΦΓΛΩΠΨΣΘΞ\x1bÆæßÉ !\"#¤%&'()*+,-./0123456789:;<=>?¡ABCDEFGHIJKLMNOPQRSTUVWXYZÄÖÑÜ§¿abcdefghijklmnopqrstuvwxyzäöñüà"
ESCAPED = {"e": "€", "<": "[", ">": "]", "/": "\\", "(": "{", ")": "}", "=": "~", "@": "|", "Λ": "^", "\n": "\f"}
TO_GSM7 = {c: bytes([i]) for i, c in enumerate(GSM7) if c != "\x1b"} | {c: bytes([27, GSM7.index(k)]) for k, c in ESCAPED.items()}
# what a keyboard writes by itself and would double the price of the message
PLAIN = str.maketrans({"’": "'", "‘": "'", "“": '"', "”": '"', "–": "-", "—": "-", "…": "...", "\u00a0": " ", "\r": None})


def unpack7(data, count, skip=0):
    bits = int.from_bytes(data, "little")
    s = "".join(GSM7[bits >> 7 * i & 127] for i in range(skip, count))
    return re.sub("\x1b(.?)", lambda m: ESCAPED.get(m[1], m[1]), s, flags=re.S)


def pack7(codes, skip=0):
    bits = 0
    for i, c in enumerate(codes):
        bits |= c << 7 * (i + skip)
    return bits.to_bytes((7 * (len(codes) + skip) + 7) // 8, "little")


def swapped(b):
    return "".join(f"{x & 15:x}{x >> 4:x}" for x in b)


def when(b):
    """seven bytes of the message centre's time -> seconds since 1970"""
    d = swapped(b)
    try:
        quarters = (int(d[12], 16) & 7) * 10 + int(d[13])
        t = datetime.datetime(2000 + int(d[:2]), *(int(d[i:i + 2]) for i in range(2, 12, 2)), tzinfo=datetime.timezone.utc).timestamp()
        return int(t - (-1 if int(d[12], 16) & 8 else 1) * quarters * 900)
    except ValueError:
        return int(time.time())


def decode(pdu):
    """received message -> sender, time, (id, part, parts) or None, text; None for what is not one"""
    b = bytes.fromhex(pdu)
    b = b[1 + b[0]:]                                    # number of the message centre
    if b[0] & 3:
        return None                                     # written here, or a report
    header, digits, kind = b[0] & 0x40, b[1], b[2]
    n = (digits + 1) // 2
    who = unpack7(b[3:3 + n], digits * 4 // 7) if kind & 0x70 == 0x50 else ("+" if kind & 0x70 == 0x10 else "") + swapped(b[3:3 + n])[:digits]
    b = b[3 + n:]
    coding, sent, size, body = b[1], when(b[2:9]), b[9], b[10:]
    wide = coding & 0xEC == 8 or coding & 0xF0 == 0xE0
    raw = coding & 0xEC == 4 or coding & 0xF4 == 0xF4
    part, port, skip = None, 0, 0
    if header:
        skip, i = body[0] + 1, 1
        while i < skip:
            tag, ln = body[i], body[i + 1]
            field = body[i + 2:i + 2 + ln]
            if tag in (0, 8):
                *ref, parts, no = field
                part = bytes(ref).hex(), no, parts
            elif tag == 5:
                port = int.from_bytes(field[:2], "big")
            i += 2 + ln
    if port:
        return (who, sent, None, "Picture message (MMS). It cannot be shown yet.") if port == 2948 and (not part or part[1] == 1) else None
    if wide:
        text = body[skip:size].decode("utf-16-be", "replace")
    elif raw:
        text = body[skip:size].decode("latin-1")
    else:
        text = unpack7(body, size, (skip * 8 + 6) // 7)
    return who, sent, part, text


def clean_number(number):
    n = re.sub(r"[\s().-]", "", number)
    return n if re.fullmatch(r"\+?\d{2,20}", n) else None


def pieces(text):
    """text -> (coding, [content of each message])"""
    text = text.translate(PLAIN)
    if all(c in TO_GSM7 for c in text):
        units, coding, whole, part = [TO_GSM7[c] for c in text], 0, 160, 153
    else:
        units, coding, whole, part = [c.encode("utf-16-be") for c in text], 8, 140, 134
    if sum(map(len, units)) <= whole:
        return coding, [b"".join(units)]
    out = [b""]
    for u in units:                                     # an emoji or an escaped letter stays in one piece
        if len(out[-1]) + len(u) > part:
            out.append(b"")
        out[-1] += u
    return coding, out


def encode(number, text, ref):
    """-> [(length for AT+CMGS, pdu)]"""
    digits = number.lstrip("+")
    who = bytes([len(digits), 0x91 if number.startswith("+") else 0x81]) + bytes.fromhex("".join(b + a for a, b in zip(*[iter(digits + "F" * (len(digits) % 2))] * 2)))
    coding, parts = pieces(text)
    if len(parts) > 20:
        raise ValueError("This text is too long.")
    out = []
    for i, p in enumerate(parts):
        head = bytes([5, 0, 3, ref & 255, len(parts), i + 1]) if len(parts) > 1 else b""
        if coding:
            size, body = len(head) + len(p), head + p
        else:
            skip = (len(head) * 8 + 6) // 7
            size = skip + len(p)
            body = (int.from_bytes(pack7(p, skip), "little") | int.from_bytes(head, "little")).to_bytes((size * 7 + 7) // 8, "little")
        t = bytes([0x41 if head else 0x01, 0]) + who + bytes([0, coding, size]) + body
        out.append((len(t), "00" + t.hex().upper()))
    return out


def key(number):
    """the same for +63917…, 63917… and 0917…"""
    d = re.sub(r"\D", "", number)
    return d[-10:] if len(d) >= 10 and not re.search(r"[A-Za-z]", number) else number.lower()


class Store:
    """A message: box in/out, state new/read or sending/sent/failed. Owned by the phone's user, the modem's service writes too."""

    def __init__(self, path=DB):
        fresh = not os.path.exists(path)
        self.path = path
        self.db = sqlite3.connect(path, timeout=10, check_same_thread=False)
        self.db.row_factory = sqlite3.Row
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS texts(id INTEGER PRIMARY KEY, peer TEXT, number TEXT, time INTEGER, box TEXT, state TEXT, text TEXT, problem TEXT DEFAULT '', told INTEGER DEFAULT 0);
            CREATE TABLE IF NOT EXISTS parts(number TEXT, ref TEXT, no INTEGER, parts INTEGER, time INTEGER, text TEXT, came INTEGER, PRIMARY KEY(number, ref, no, parts));
            CREATE TABLE IF NOT EXISTS names(peer TEXT PRIMARY KEY, name TEXT);
            CREATE INDEX IF NOT EXISTS peers ON texts(peer, id);""")
        if fresh and os.geteuid() == 0:
            with contextlib.suppress(KeyError):
                u = pwd.getpwuid(1000)
                os.chown(path, u.pw_uid, u.pw_gid)
            os.chmod(path, 0o600)

    def _add(self, number, t, box, state, text):
        return self.db.execute("INSERT INTO texts(peer, number, time, box, state, text) VALUES(?,?,?,?,?,?)", (key(number), number, t, box, state, text)).lastrowid

    def received(self, number, t, part, text):
        with self.db:
            if not part:
                self._add(number, t, "in", "new", text)
                return
            ref, no, parts = part
            self.db.execute("INSERT OR REPLACE INTO parts VALUES(?,?,?,?,?,?,?)", (number, ref, no, parts, t, text, int(time.time())))
            self.join(number, ref, parts)

    def join(self, number, ref, parts, anyway=False):
        rows = self.db.execute("SELECT no, time, text FROM parts WHERE number=? AND ref=? AND parts=? ORDER BY no", (number, ref, parts)).fetchall()
        if not rows or len(rows) < parts and not anyway:
            return
        have = {r["no"]: r["text"] for r in rows}
        self._add(number, min(r["time"] for r in rows), "in", "new", "".join(have.get(i + 1, " […] ") for i in range(parts)))
        self.db.execute("DELETE FROM parts WHERE number=? AND ref=? AND parts=?", (number, ref, parts))

    def join_old(self):
        """long messages whose rest did not come within an hour"""
        with self.db:
            for r in self.db.execute("SELECT number, ref, parts FROM parts GROUP BY number, ref, parts HAVING max(came) < ?", (int(time.time()) - 3600,)).fetchall():
                self.join(*r, anyway=True)

    def outgoing(self, number, text):
        with self.db:
            return self._add(number, int(time.time()), "out", "sending", text)

    def outcome(self, id, state, problem=""):
        with self.db:
            self.db.execute("UPDATE texts SET state=?, problem=? WHERE id=? AND box='out'", (state, problem, id))

    def give_up(self):
        with self.db:
            self.db.execute("UPDATE texts SET state='failed', problem='The phone was interrupted while sending.' WHERE state='sending'")

    def get(self, id):
        return self.db.execute("SELECT * FROM texts WHERE id=?", (id,)).fetchone()

    def chats(self):
        return [dict(r) for r in self.db.execute("""
            SELECT t.peer, t.number, t.time, t.text, t.box, t.state, coalesce(n.name, '') AS name,
                (SELECT count(*) FROM texts u WHERE u.peer=t.peer AND u.state='new') AS unread
            FROM texts t LEFT JOIN names n ON n.peer=t.peer WHERE t.id IN (SELECT max(id) FROM texts GROUP BY peer) ORDER BY t.id DESC""")]

    def chat(self, peer):
        return [dict(r) for r in self.db.execute("SELECT id, number, time, box, state, text, problem FROM (SELECT * FROM texts WHERE peer=? ORDER BY id DESC LIMIT 500) ORDER BY id", (peer,))]

    def read(self, peer):
        with self.db:
            return self.db.execute("UPDATE texts SET state='read', told=1 WHERE peer=? AND state='new'", (peer,)).rowcount

    def untold(self):
        """new messages nobody was notified about; each comes once"""
        with self.db:
            rows = [dict(r) for r in self.db.execute("SELECT t.id, t.peer, t.number, t.text, coalesce(n.name, '') AS name FROM texts t LEFT JOIN names n ON n.peer=t.peer WHERE t.state='new' AND t.told=0 ORDER BY t.id")]
            self.db.executemany("UPDATE texts SET told=1 WHERE id=?", [(r["id"],) for r in rows])
        return rows

    def unread(self):
        return self.db.execute("SELECT count(*) FROM texts WHERE state='new'").fetchone()[0]

    def name(self, peer, name):
        with self.db:
            if name.strip():
                self.db.execute("INSERT OR REPLACE INTO names VALUES(?,?)", (peer, name.strip()[:60]))
            else:
                self.db.execute("DELETE FROM names WHERE peer=?", (peer,))

    def remove(self, id=None, peer=None):
        with self.db:
            self.db.execute("DELETE FROM texts WHERE id=? OR peer=?", (id, peer))


def cost(text):
    """number of messages a text is sent as"""
    return len(pieces(text)[1]) if text else 0
