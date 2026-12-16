<div align="center">

<img src="https://i.imgur.com/sza2hym.jpeg" alt="F5 Pause Menu" width="100%" />

<br /><br />

<a href="https://dc.f5stud.io"><img src="https://img.shields.io/discord/1396957541530865927?label=discord&style=for-the-badge&color=5865F2&labelColor=16161d" alt="Discord" /></a>

<br /><br />

<img src="https://img.shields.io/badge/Multi--Framework-QBX_·_QB_·_ESX-f5a623?style=flat-square&labelColor=16161d" alt="Multi-Framework" />&nbsp;
<img src="https://img.shields.io/badge/MySQL-auto--detected-f5a623?style=flat-square&labelColor=16161d" alt="MySQL" />&nbsp;
<img src="https://img.shields.io/badge/Map-native_·_3D-f5a623?style=flat-square&labelColor=16161d" alt="Map modes" />&nbsp;
<img src="https://img.shields.io/badge/NUI-no_build_step-f5a623?style=flat-square&labelColor=16161d" alt="No build step" />

<br /><br />

A pause menu that replaces the GTA pause screen on ESC.<br />
The real GTA map and game settings, a staff-editable server handbook, a character panel and a Discord link.

<br />

[**Read the Docs**](https://docs.f5stud.io/docs/f5-pausemenu/installation) &nbsp;&nbsp;&middot;&nbsp;&nbsp; [**Join Discord**](https://dc.f5stud.io)

</div>

<br />

<img src="https://raw.githubusercontent.com/andreasbm/readme/master/assets/lines/rainbow.png" alt="" width="100%" />

<br />

<div align="center">
<h2>Why F5 Pause Menu?</h2>
</div>

<br />

<table align="center">
<tr>
<td align="center" width="25%">
<br />
<img src="https://img.shields.io/badge/-Real_GTA_Settings-f5a623?style=for-the-badge&labelColor=f5a623" alt="" />
<br /><br />
<sub>Categories, options and values are <b>read from the game</b> and changed by the game itself. Graphics <b>Apply</b>, a <b>VRAM meter</b> and FiveM key bindings included.</sub>
<br /><br />
</td>
<td align="center" width="25%">
<br />
<img src="https://img.shields.io/badge/-Two_Map_Modes-f5a623?style=for-the-badge&labelColor=f5a623" alt="" />
<br /><br />
<sub>The <b>native GTA map</b> with a searchable locations list, or a <b>live 3D map</b> flying over the city with blips, waypoints, GPS routes and postal codes.</sub>
<br /><br />
</td>
<td align="center" width="25%">
<br />
<img src="https://img.shields.io/badge/-Server_Handbook-f5a623?style=for-the-badge&labelColor=f5a623" alt="" />
<br /><br />
<sub>Rules and guides inside the menu. Staff <b>edit in game</b> and publish with one click, <b>no restart</b>. Up to <b>12 sections</b>, saved in MySQL.</sub>
<br /><br />
</td>
<td align="center" width="25%">
<br />
<img src="https://img.shields.io/badge/-Multi--Framework-f5a623?style=for-the-badge&labelColor=f5a623" alt="" />
<br /><br />
<sub><b>Qbox, QBCore, ESX</b> + custom forks. <b>Auto-detects</b> the framework and your MySQL resource. No npm, no frontend build.</sub>
<br /><br />
</td>
</tr>
</table>

<br />

<img src="https://raw.githubusercontent.com/andreasbm/readme/master/assets/lines/rainbow.png" alt="" width="100%" />

<br />

<div align="center">
<h2>Quick Start</h2>
</div>

<br />

Place `f5_pausemenu` in your resources folder (keep the folder name), then add to `server.cfg`:

```cfg
ensure oxmysql      # or mysql-async / ghmattimysql
ensure qbx_core     # or qb-core / es_extended
ensure f5_pausemenu
```

> **That's it.** The tables create themselves on startup. Set your server name, logo and Discord invite in `config.lua`, join with a loaded character and press `ESC`. `/pausemenu` opens and closes the menu as a fallback.

<br />

<img src="https://raw.githubusercontent.com/andreasbm/readme/master/assets/lines/rainbow.png" alt="" width="100%" />

<br />

<div align="center">
<h2>At a Glance</h2>
</div>

<br />

<div align="center">

| | |
|:---|:---|
| **Home Screen** | Resume &nbsp;&bull;&nbsp; Map &nbsp;&bull;&nbsp; Settings &nbsp;&bull;&nbsp; Leave &nbsp;&bull;&nbsp; Handbook &nbsp;&bull;&nbsp; Discord |
| **Character Panel** | Name &nbsp;&bull;&nbsp; Job &amp; Grade &nbsp;&bull;&nbsp; Bank &nbsp;&bull;&nbsp; Cash &nbsp;&bull;&nbsp; Server ID |
| **Map Modes** | Native GTA map &nbsp;&bull;&nbsp; Live 3D map |
| **Map Tools** | Locations List &nbsp;&bull;&nbsp; Search &nbsp;&bull;&nbsp; Waypoints &nbsp;&bull;&nbsp; GPS Route &nbsp;&bull;&nbsp; Postal Codes |
| **Game Settings** | GTA Categories &nbsp;&bull;&nbsp; Graphics Apply &nbsp;&bull;&nbsp; VRAM Meter &nbsp;&bull;&nbsp; FiveM Key Bindings |
| **Player Preferences** | Layout &nbsp;&bull;&nbsp; Corners &nbsp;&bull;&nbsp; Menu &amp; Text Size &nbsp;&bull;&nbsp; Blur &nbsp;&bull;&nbsp; Accent Color &nbsp;&bull;&nbsp; Reduce Motion |
| **Handbook** | In-game Editor &nbsp;&bull;&nbsp; Markdown &nbsp;&bull;&nbsp; Section Icons &nbsp;&bull;&nbsp; Publish Without Restart |
| **Access Control** | ACE Permission `f5_pausemenu.rules` &nbsp;&bull;&nbsp; Framework Groups (god / admin) |
| **Frameworks** | Qbox &nbsp;&bull;&nbsp; QBCore &nbsp;&bull;&nbsp; ESX &nbsp;&bull;&nbsp; Custom &nbsp;<sub>(auto-detected)</sub> |
| **Database** | oxmysql &nbsp;&bull;&nbsp; mysql-async &nbsp;&bull;&nbsp; ghmattimysql &nbsp;<sub>(auto-detected)</sub> |
| **Integration** | Exports &nbsp;&bull;&nbsp; Local Event &nbsp;&bull;&nbsp; State Bag |
| **Requirements** | Qbox / QBCore / ESX server &nbsp;&bull;&nbsp; MySQL |

</div>

<br />

<img src="https://raw.githubusercontent.com/andreasbm/readme/master/assets/lines/rainbow.png" alt="" width="100%" />

<br />

<details>
<summary><b>Configuration</b></summary>

<br />

```lua
Config = {
    -- Server name and logo shown in the menu. The logo path is relative to html/.
    Name = 'RefreshRP',
    Logo = 'assets/brand/refresh-placeholder.svg',

    -- mode: 'auto', 'qbx', 'qb', 'esx' or 'custom'. 'custom' is for a modified core built on `base`.
    -- notify: 'auto' uses ox_lib when it is running, 'framework' always uses the core's own notifications.
    Framework = { mode = 'auto', notify = 'auto', custom = { base = 'qbx' } },

    -- 'native' is the GTA map, '3d' is the camera flying over the city.
    MapMode = 'native',

    -- Look of the menu until a player changes it in settings.
    -- layout: 'tabs' or 'sidebar'. corners: 'round' or 'sharp'.
    -- menuScale: 0.65, 0.85, 1 or 1.15. textScale: 0.9, 1.15, 1.35 or 1.5.
    Panel = { layout = 'tabs', corners = 'round', accent = '#9ae1c6', menuScale = 0.85, textScale = 1.15, blur = true },

    -- Discord invite behind the Discord button. Leave empty to hide the button.
    Discord = 'https://discord.com/invite/4xJCc6tzE9',

    -- Who can edit the handbook: anyone with this ACE, or one of these framework groups.
    RulesAce = 'f5_pausemenu.rules',
    RulesPermissions = { 'god', 'admin' },

    -- Handbook limits: characters per section and number of sections.
    RulesLimit = 20000,
    MaxTabs = 12,

    -- Sections a fresh install starts with, and what "Restore defaults" brings back.
    DefaultRules = {
        { id = 'server-rules', title = 'Server rules', icon = 'rules', content = '' },
        { id = 'crime-police', title = 'Crime & police', icon = 'shield', content = '' },
        { id = 'getting-started', title = 'Getting started', icon = 'compass', content = '' }
    },

    -- Postal codes for the map: { code = '123', x = 0.0, y = 0.0, z = 0.0 }. Empty turns them off.
    Postals = {},

    -- 3D map camera: fly-in time in ms and the lowest and highest zoom, in metres.
    Camera = { transition = 1400, minHeight = 100, maxHeight = 6500 }
}
```

The shipped name, logo and Discord invite are examples. Put your own logo in `html/assets/brand/`.

</details>

<details>
<summary><b>Map</b></summary>

<br />

Both modes use the blips that already exist in the game. The menu adds no places of its own.

| Mode | What it does |
|:---|:---|
| **Native** <sub>(default)</sub> | The real GTA map in full screen, with a **Locations** panel sorted by distance, search, category toggles and waypoint status |
| **3D** | A scripted camera above the live world: move, rotate, zoom and find me, without moving the character. Blip icons, the waypoint and the GPS route are drawn above the rooftops |
| **Postal Codes** | Fill `Config.Postals` to search by postal code and show nearby codes on the 3D map |
| **Blip Icons** | Downloaded from `docs-backend.fivem.net` and cached on each player's PC for 24 hours, with a local fallback icon |

While the 3D map is open, other players, NPCs and vehicles are hidden for the viewer only, and the viewer's weather and time are set to clear and 08:00. Leaving the map restores the previous state.

</details>

<details>
<summary><b>Settings</b></summary>

<br />

<img src="https://docs.f5stud.io/img/f5-pausemenu/settings-panel.png" alt="Settings, Panel tab" width="100%" />

<br /><br />

| Part | What it does |
|:---|:---|
| **Game Settings** | Every GTA category appears as a tab. Locked options stay visible with the reason |
| **Graphics** | Changes wait for **Apply changes**, which uses GTA's own confirmation. A VRAM meter warns near capacity |
| **Key Bindings** | Opens the FiveM key bindings screen for the bindings your resources register |
| **Native Screens** | Options the menu cannot change open the standard GTA settings, then return to the pause menu |
| **Panel** | The menu's own preferences: layout, corners, sizes, blur, sound volume, accent color, reduce motion, postal codes and route display |

Panel preferences are saved in the `f5_pausemenu_settings` table and linked to the player's Rockstar license, so they follow the account across characters and PCs. Game settings are saved by GTA itself.

</details>

<details>
<summary><b>Handbook</b></summary>

<br />

<img src="https://docs.f5stud.io/img/f5-pausemenu/handbook.png" alt="Handbook" width="100%" />

<br /><br />

Staff write the handbook in game with a Write / Split / Preview editor and publish it to every player at once. Text uses a small Markdown subset: headings, lists, quotes, bold, italic and `https://` links. HTML stays plain text.

A player can edit with the `f5_pausemenu.rules` ACE or one of the groups in `Config.RulesPermissions`. To allow only selected staff, set `RulesPermissions = {}` and grant the ACE:

```cfg
add_ace group.guideeditor f5_pausemenu.rules allow
add_principal identifier.license:YOUR_LICENSE group.guideeditor
```

The server checks the permission on every save, rate-limits saves and rejects a save that would overwrite a newer version from another editor. When `f5_chat` is running, its custom emotes can be used in the handbook.

</details>

<details>
<summary><b>Framework &amp; Database</b></summary>

<br />

f5_pausemenu **auto-detects** your framework when it starts, in the order Qbox, QBCore, ESX. Running a renamed or modified core? Set `Framework.mode = 'custom'` and point `base` at the framework it derives from. Developed and tested in game on Qbox.

| Layer | Supported |
|:---|:---|
| **Frameworks** | Qbox &bull; QBCore &bull; ESX &bull; Custom |
| **Database** | oxmysql &bull; mysql-async &bull; ghmattimysql |
| **Notifications** | ox_lib when present, otherwise the framework's own notify |
| **Tables** | `f5_pausemenu_guide` &bull; `f5_pausemenu_settings`, created and repaired from `install.sql` on every start |

Start your MySQL resource and your framework before `f5_pausemenu`. After replacing files, run `refresh` and then `restart f5_pausemenu` in the server console.

</details>

<details>
<summary><b>Integration</b></summary>

<br />

All integration points are client-side.

```lua
local open = exports['f5_pausemenu']:IsOpen()

exports['f5_pausemenu']:Close()

AddEventHandler('f5_pausemenu:visibility', function(open)
end)

local isOpen = LocalPlayer.state.pauseMenuOpen
```

| Point | What it does |
|:---|:---|
| **`IsOpen()`** | Returns `true` while the menu is open or opening |
| **`Close()`** | Closes the menu and releases NUI focus, the camera, the map and everything else it took over |
| **`f5_pausemenu:visibility`** | Local client event fired with `true` on open and `false` on close |
| **`pauseMenuOpen`** | State bag on the local player, not replicated |

While the menu is open, other full-screen NUI resources such as a HUD are hidden and reappear when it closes. The menu does not open over another resource's NUI focus or scripted camera.

</details>

<br />

<img src="https://raw.githubusercontent.com/andreasbm/readme/master/assets/lines/rainbow.png" alt="" width="100%" />

<br />

<div align="center">

<a href="https://docs.f5stud.io/docs/f5-pausemenu/installation"><img src="https://img.shields.io/badge/read_the_docs-docs.f5stud.io-f5a623?style=for-the-badge&labelColor=16161d&logoColor=white" alt="Documentation" height="35" /></a>
&nbsp;&nbsp;
<a href="https://dc.f5stud.io"><img src="https://img.shields.io/badge/join-discord-5865F2?style=for-the-badge&labelColor=16161d&logoColor=white" alt="Discord" height="35" /></a>
&nbsp;&nbsp;
<a href="https://f5stud.io"><img src="https://img.shields.io/badge/visit-f5stud.io-white?style=for-the-badge&labelColor=16161d&logoColor=white" alt="Website" height="35" /></a>

<br /><br />

<sub>Made by <a href="https://f5stud.io"><b>F5 Studio</b></a></sub>

</div>
