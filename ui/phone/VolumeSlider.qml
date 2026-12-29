import qs.services

GlassSlider {
    low: "volume_mute"; high: "volume_up"
    value: Audio.sink?.audio?.muted ? 0 : Audio.value
    onMoved: v => { if (Audio.sink?.audio) { Audio.sink.audio.muted = false; Audio.sink.audio.volume = v; } }
}
