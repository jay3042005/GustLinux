# phone.ico: a screen with a phone in front, drawn here.
from PIL import Image, ImageDraw
S = 1024
im = Image.new("RGBA", (S, S)); d = ImageDraw.Draw(im)
d.rounded_rectangle((40, 40, 984, 984), 220, fill="#0a84ff")
d.rounded_rectangle((180, 260, 844, 700), 50, fill="white"); d.rounded_rectangle((400, 740, 624, 790), 25, fill="white")
d.rounded_rectangle((590, 430, 830, 860), 56, fill="#0a84ff"); d.rounded_rectangle((620, 460, 800, 830), 36, fill="white")
im.save("phone.ico", sizes=[(s, s) for s in (16, 20, 24, 32, 48, 64, 128, 256)])
