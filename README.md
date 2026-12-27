# RoleCAD for FiveM

Connects a FiveM server to [RoleCAD](https://rolecad.app), a free, hosted dispatch and records system (CAD/MDT) for police, ambulance, fire, mechanics and court.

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
