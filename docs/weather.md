# Weather-aware light (#21)

Status: prototype in the web page, behind a **Clima real** button. The Mac app doesn't use it yet.

## What it does

With **Clima real** on, the page asks for the current cloud cover, precipitation and weather code at the chosen
place, and greys the light to match: a few clouds change nothing, from about 25 % the sun gets weaker and
less saturated, and from about 90 % (or with rain, snow or fog) the room looks like the "Lluvia" scene's sky.
The light eases into a new sky over a few seconds.

- It only changes the live light. Moving the time or playing the day shows a clear sky, because the forecast
  for other hours isn't fetched.
- It asks again every 30 minutes, and after a failure waits 5 minutes before trying again.
- Without news for 3 hours (offline, or the service is down) the light goes back to a clear sky, and the note
  under the buttons says so.
- It is off by default, remembered per browser, and never on in the app's embedded page (`?mode=…`).

The mapping is `weatherShade()` and `weatherTarget()` in `web/index.html`, tested in
`web/tests/weather.test.mjs`. `lightFor()` takes the result as `clouds` (0 to 1) and applies the same grey sky
the "Lluvia" scene always had, so `clouds = 1` looks exactly like that scene's light and `clouds = 0` changes
nothing.

## Provider

| | Open-Meteo | WeatherKit (Apple) | MET Norway |
|---|---|---|---|
| Key or account | None | Apple Developer Program membership | None, but a `User-Agent` that identifies the app |
| Free use | Non-commercial only; a commercial product needs a paid plan | 500,000 calls a month with the membership | Free, with attribution |
| Limits | 600 a minute, 5,000 an hour, 10,000 a day, 300,000 a month, per IP | 500,000 a month for the whole app | Fair use; must cache and respect `Expires` |
| Attribution | Data under CC BY 4.0 | Apple Weather mark and a link to the data sources | CC BY 4.0 |
| Works from the web page | Yes (CORS) | REST API, needs a signed token from a server | Yes, but browsers can't set `User-Agent` |

**Decision for the prototype: Open-Meteo.** No key, no server, works straight from the page, and one call every
30 minutes per user is far below the limits (48 a day). It covers the web page as it is today: free and
non-commercial.

**For the Mac app:** Open-Meteo is fine while Screensun is free and has no ads or subscription. If it ever
becomes a paid product, either buy an Open-Meteo plan or switch to WeatherKit, which needs the Apple Developer
membership that #4 (notarization) also needs. WeatherKit would be the better fit then: it's built into macOS 13+,
and Apple handles the privacy story.

## Privacy

Turning it on sends the place to a third party, so it is opt-in and the note says so next to the data credit:

- Only the coordinates are sent, rounded to one decimal (about 10 km). The city name, the time zone and the
  Mac's precise location never are.
- Open-Meteo's terms say the free API may log IP addresses and request URLs (which contain the coordinates)
  for maintenance and abuse prevention, doesn't share them, and deletes them after 90 days.
- In the app, the welcome says the location "no sale de tu Mac". The app version must keep weather off until
  the user turns it on, and say then that the rounded location goes to the weather service.

## Not done

- **Rain on the glass.** The prototype only changes the light. Drawing raindrops over any scene (not just
  "Lluvia") needs the rain pass of the shader to be mixed in by amount; worth doing in the app version.
- **Night.** At night the weather barely shows, because there's no sun to dim. Clouds lit by the city at night
  are a possible later touch.
- **Wind.** The leaves in "Follaje" could sway with the real wind (`wind_speed_10m`).

## Follow-up for the Mac app (to file once the prototype looks right)

> **Real weather in the Mac app**
>
> Bring the web prototype's "Clima real" (#21, `docs/weather.md`) to the app: a "Clima real" toggle in the
> menu (off by default) that explains, before turning on, that the rounded location goes to Open-Meteo every
> 30 minutes. The page gets a `setWeather(on)` bridge call; the app passes the toggle, the page does the
> fetching. Applies to the wallpaper, the lock screen picture and the screen saver.
>
> Acceptance: off by default; turning it on asks first; the light greys with real clouds and goes back to
> clear after 3 hours offline; the lock screen picture matches; no request while it's off (checked in CI).
