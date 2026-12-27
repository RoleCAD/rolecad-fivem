-- The server key does not belong here. Put it into server.cfg:
--   set rolecad_key "rcad_..."
--   ensure rolecad
-- On FasterMP it goes into server.toml, see README.md.

Config = {}

-- Key that opens the tablet. Players can change it in the FiveM settings.
Config.TabletKey = 'F9'
Config.TabletKeyFasterMP = 'F7' -- FasterMP opens its own console with F9

-- Chat commands. Set one to false to switch it off, or rename it if another script uses it.
Config.Commands = {
    tablet = 'mdt',       -- /mdt
    emergency = '911',    -- /911 Two armed men at the store
    info = '311',         -- /311 My car broke down
    duty = 'cadduty',     -- /cadduty starts or ends your shift
    status = 'status',    -- /status busy (available, enroute, onscene, busy, transport, break)
    panic = 'panic',      -- /panic
    plate = 'plate',      -- /plate, or /plate 46EEK572
    bodycam = 'bodycam',  -- /bodycam starts and stops a recording
    radio = 'cadradio',   -- /cadradio 6 changes the radio channel, /cadradio goes back to your own, /cadradio 0 leaves
    link = 'cadlink',     -- /cadlink ABC123 connects a character with a RoleCAD account
}

-- Who gets /911 and /311 calls: police, ems, fire, mechanic, justice.
Config.EmergencyTargets = { 'police', 'ems' }
Config.InfoTargets = { 'police', 'mechanic' }

-- Automatic plate alerts for on-duty police drivers. Set to false to disable.
-- Add custom patrol vehicle spawn names here.
Config.Anpr = { 'police', 'police2', 'police3', 'police4', 'sheriff', 'sheriff2' }

-- Seconds between two calls by the same player.
Config.CallCooldown = 30

-- Load characters, vehicles and licences from ESX, QBCore or Qbox. Needs oxmysql. Only reads your database.
Config.Sync = true

-- Minutes between two looks for changed characters and vehicles.
Config.SyncInterval = 30

-- Small card with callsign and status while on duty.
Config.ShowUnitCard = true

-- Departments with a bodycam. The clip has no sound. It waits on rolecad.app for a week, or stays for good in a file.
Config.BodycamDepartments = { 'police' }
Config.BodycamSeconds = 60 -- 60 at most

-- Key for the bodycam. Empty means that players choose one in the FiveM settings.
Config.BodycamKey = ''

-- Radio channel of each department, set at the start of a shift. Works with pma-voice and SaltyChat and does
-- nothing without them. Set Config.Radio to false if another script takes care of the radio.
Config.Radio = { police = 1, ems = 2, fire = 3, mechanic = 4, justice = 5 }
Config.RadioChannels = 10 -- the highest channel for /cadradio

-- Tablet in the hands while it is open.
Config.TabletAnimation = true

-- For frameworks other than ESX, QBCore and Qbox. Return the character or nil:
--   { id = 'char:123', name = 'John Doe', job = 'police', grade = 2 }
Config.GetCharacter = nil -- function(source) return nil end
