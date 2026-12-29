import qs

GlassSlider { from: 0.02; low: "light_mode"; high: "light_mode"; value: Sys.brightness; onMoved: v => Sys.setBrightness(v) }
