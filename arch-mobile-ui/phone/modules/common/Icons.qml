pragma Singleton
import Quickshell
import qs.services
// No weather source here: day or night instead.
Singleton { function getWeatherIcon(code) { return DateTime.hour24 >= 6 && DateTime.hour24 < 18 ? "sunny" : "bedtime"; } }
