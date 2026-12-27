# RoleCAD for FiveM

Connects a FiveM or [FasterMP](https://fastermp.app) server to [RoleCAD](https://rolecad.app), a free, hosted dispatch and records system (CAD/MDT) for police, ambulance, fire, mechanics and court.

- **Tablet** in the game, on F9 or `/mdt`
- **Calls** with `/911` and `/311`, a panic button, and units live on the map
- **Bodycam**: record up to 60 seconds and add the clip to a file
- **Radio**: units join the channel of their department in [pma-voice](https://github.com/AvarianKnight/pma-voice) or SaltyChat
- **Automatic plate alerts** for stolen vehicles and active alerts. On-duty police drivers scan vehicles ahead in the models listed in `Config.Anpr`. Set it to `false` to disable. Manual `/plate` still works.
- **Sync** of characters, vehicles and licenses from ESX, QBCore and Qbox. It only reads your database.

## Install

1. Create your server on [rolecad.app](https://rolecad.app/signup), then a key under **Settings > FiveM server**.
2. Download `rolecad.zip` from the [latest release](https://github.com/RoleCAD/rolecad-fivem/releases/latest) and unpack it into `resources`. The folder has to be named `rolecad`.
3. Add this to the end of `server.cfg`, after your framework and oxmysql:

```
set rolecad_key "rcad_..."
ensure rolecad
```

Keep the key secret. It belongs in `server.cfg` only, never in `config.lua`.

Check **Settings > FiveM server** after restarting for the latest sync result and the number of characters and vehicles scanned. Framework sync needs oxmysql. Without a framework, players link themselves with `/cadlink`.

## FasterMP (beta)

The same folder runs on a FasterMP server. Put the key into `server.toml` instead of `server.cfg`, and allow the resource to reach rolecad.app. If a section already exists, add the line to it:

```toml
[convars]
rolecad_key = "rcad_..."

[network.resources]
rolecad = ["rolecad.app"]

[network.pages]
rolecad = ["rolecad.app"]
```

Then restart the server. Keep the key out of `[convars_players]`, which every player can read.

- The tablet opens with **F7** or `/mdt`, because F9 is the console of FasterMP. The first time, FasterMP asks the player to allow rolecad.app. After a yes, press F7 again. Someone who said no can type `nui net approve rolecad` in the F9 console.
- The tablet needs the Windows client. Commands work everywhere.
- Calls, duty, status, panic alarm, plate checks and GPS work. The dispatch shows a map of Leonida. It has no postal codes.
- Not available there: bodycam, radio channels, automatic plate alerts, sync, and the tablet in the hands of the character.
- Players link themselves with `/cadlink`, unless `Config.GetCharacter` returns a job.

Tested with the server and script engine of FasterMP build 213, not yet with players in the game. Please report what you find.

## Commands

| Command | |
|---|---|
| `/mdt` | Opens the tablet |
| `/911 text`, `/311 text` | Sends a call |
| `/cadduty` | Starts or ends a shift |
| `/status busy` | `available`, `enroute`, `onscene`, `busy`, `transport` or `break` |
| `/panic` | Panic alarm |
| `/plate 46EEK572` | Checks a plate |
| `/bodycam` | Starts and stops a recording |
| `/cadradio 6` | Changes the radio channel. Without a number: back to your own. `0`: leaves the radio |
| `/cadlink CODE` | Connects a character with a RoleCAD account |

Rename commands, switch them off and set everything else in [`config.lua`](config.lua).

## Use it from other scripts

All exports are server-side.

```lua
exports.rolecad:CreateCall({
    title = 'Store robbery', coords = vector3(24.5, -1346.2, 29.5), location = 'Innocence Blvd',
    priority = 1, targets = { 'police' },
})
exports.rolecad:GetUnit(source)    -- { callsign, status, department, channel }, or nil when off duty
exports.rolecad:OpenTablet(source)
```

## Help

Open an [issue](https://github.com/RoleCAD/rolecad-fivem/issues) or write to hello@rolecad.app. Please leave your server key out of both.

## License

[GPL-3.0](LICENSE). The website rolecad.app is a hosted service and not part of this repository.
