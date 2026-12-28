<div align="center">

<img src=".github/banner.webp" alt="FD_Fishing: an angler at sunset next to the sonar screen. Fish anywhere, compete in tournaments, sell your catch, track your progress." width="100%">

# 🎣 FD_Fishing

### Read the water. Work the line. Beat the record.

**Sonar fishing for FiveM**, with a market that reacts to what players sell.

![Framework](https://img.shields.io/badge/QBCore%20%7C%20QBox%20%7C%20ESX-via%20FD--bridge-orange?style=for-the-badge)
![Database](https://img.shields.io/badge/oxmysql-required-blue?style=for-the-badge)
![Discord](https://img.shields.io/badge/Support-Discord-5865F2?style=for-the-badge&logo=discord&logoColor=white)

</div>

---

## ✨ Features

- 🎯 **Cast anywhere there is water.** Hold to charge the cast, let go to throw. The bobber lands where you aim.
- 🐟 **25 species** in fresh water, along the coast and in the deep sea. Some only bite at night, three only in a thunderstorm.
- ⛈️ **Weather and time of day** change how fast fish bite and how rare they are.
- 💪 **A real fight.** Reel when the fish tires, give line when it runs. Fish fight in 4 different ways.
- 📟 **Handheld sonar** with your catch log, market prices for legal and illegal fish, server records and top anglers.
- 📍 **Feeding hotspots** that move around the map, with faster bites and better odds.
- 📉 **Living market.** Every fish sold lowers its price for everyone, and one species is always in demand.
- 📋 **Daily contracts.** Dock traders pay extra for specific fish, with new orders every day.
- 🏆 **Tournaments** that start by themselves. Fish are scored by size for their species, so shore anglers can win.
- 🕸️ **Nets** that keep catching while you are away.
- ⚓ **Anchor** to hold a boat still while you fish from its deck.
- 🍳 **Cooking.** Grill your catch into meals that fill hunger and give fishing luck.
- ⚙️ **Reel and line upgrades** that work with every rod.
- 🚤 **Boat rental** with a deposit, to reach the deep sea. One button puts you straight in the driver's seat.
- 🌙 **Poaching.** Protected species only bite on blood chum, only sell to the smuggler, and can tip off the police.
- 🧰 **10 levels, 4 rods, 4 baits**, junk and sunken chests.
- 🛡️ **Server-side catches.** The server picks every fish and checks every cast, fight time, sale and rental.

## 📦 Requirements

| | Resource |
|---|---|
| 🌉 | [FD-bridge](https://github.com/Friskky1/FD-bridge) |
| 🗄️ | oxmysql |
| 🖱️ | A target script and inventory supported by FD-bridge |

## 🚀 Installation

1. 📁 Put `FD_Fishing` in your resources folder. If you downloaded the ZIP from GitHub, rename `FD_Fishing-main` to `FD_Fishing`.
2. 🎒 Add the items to your inventory:

   | Inventory | Paste this file | Into | Copy `images/*.png` to |
   |---|---|---|---|
   | qb-inventory | `install/qb-core_items.lua` | `qb-core/shared/items.lua` | `qb-inventory/html/images/` |
   | ox_inventory | `install/ox_inventory_items.lua` | `ox_inventory/data/items.lua` | `ox_inventory/web/images/` |

3. ⚙️ In `server.cfg`, after `ensure FD-bridge`:
   ```
   ensure FD_Fishing
   ```
4. 🔁 Restart the server, so the new items load.

The database tables are created on the first start. You can also run `sql/install.sql` yourself.

> ⚠️ **ox_inventory and ESX:** protected species are paid with qb-core's `markedbills` item by default. Change `giveBlackMoney` at the top of `server/main.lua`; the lines to use are written above it.

> 🍽️ **ESX:** meals fill hunger on qb-core and Qbox by default. The line for esx_status is above `onMealEaten` at the top of `server/main.lua`.

## 🎮 How to play

1. Buy a rod and bait from a dock trader (fish icon on the map).
2. Stand near water and use the rod.
3. Hold **Space** or **left mouse** to charge, let go to cast.
4. When it says **Strike!**, press the same button.
5. Hold to reel. Let go when the fish runs. Too much tension snaps the line, a slack line loses the fish.
6. Press **Q** to put the rod away.

Using a bait item puts that bait on the hook. Without a choice, your best legal bait is used.

- **Net:** face open water and use it. Come back later and target the buoy to pull it up.
- **Anchor:** use it on or next to a boat to drop it, and again to raise it. It is not used up.
- **Camp grill:** use it on solid ground, then choose what to cook. The meals can be eaten from your inventory.
- **Contracts and upgrades:** talk to a dock trader.
- **Tournaments:** every legal fish you land counts. The standings are on the sonar.

## ⚙️ Configuration

| File | What it holds |
|---|---|
| `config.lua` | Rods, bait, gear, upgrades, levels, bite times, weather, time of day, market, contracts, tournaments, nets, cooking, poaching, boats, chest loot and traders |
| `shared/fish.lua` | Species: water, weight, price, rarity and fighting style |
| `shared/locations.lua` | Water zones and hotspots |
| Top of `server/main.lua` | Who may fish, black money, hunger from meals, dispatch, boat keys, Discord logs |
| `server/database.lua` | Every database query |

### Traders

Every trader has its own block in `Config.Traders`, split into small tables:

| Table | What it holds |
|---|---|
| `enabled`, `label` | `false` removes the trader. The label is the name at the top of the shop |
| `ped` | `model`, `coords`, `scenario` and the `talk` text on the target option |
| `blip` | Map icon `label`, `sprite`, `color` and `scale`. Traders with the same label and sprite share one entry in the map list |
| `shop` | `items` for sale, a `priceMultiplier`, and `upgrades` to offer reel and line upgrades |
| `fish` | `buys` `'legal'` or `'protected'` fish, a `priceMultiplier`, and `contracts` for the daily contracts |
| `boats` | `models` for rent and the `spawn` point |

Remove `blip`, `shop`, `fish` or `boats` to switch that part off. Copy a block and give it a new name to add another trader. The three docks share the item list `dockItems` and the map icon `dockBlip`, just above the traders.

### Admin

`/fishingadmin` opens a small screen where you enter a player ID and change that player's level, XP and tackle upgrades, move the feeding hotspot or start a tournament. The player must be online. Admins who may use every command have it already. For others: `add_ace group.admin command.fishingadmin allow`. Every change is printed in the server console.

`fishtournament` starts a tournament from the server console. To let admins use it in game: `add_ace group.admin command.fishtournament allow`.

Set `Config.DiscordWebhook` to log new records and suspicious requests.

## ❓ Troubleshooting

| Problem | Fix |
|---|---|
| Using the rod does nothing | The items are not in your inventory's item list, or the server was not restarted after adding them |
| Items have no picture | Copy `images/*.png` to your inventory's image folder |
| "Your line has to land on open water" | The cast hit land, a pier or a rock. Turn, or charge it longer or shorter |
| "Deep sea needs fishing level 4" | Level up in fresh water or along the coast first |
| Rented boats have no full tank | Set `Config.FuelResource` to your fuel script's name |
| The smuggler takes no fish | See the ox_inventory and ESX note under Installation |

## 📌 Known limitations

- The hotspot, the species in demand and a running tournament start fresh after a restart. Levels, records, prices, upgrades, contracts and nets are kept.
- Only the owner sees a net and its buoy, so nets cannot be stolen.
- Tournament prizes go to players who are online when it ends. Leaving removes your score.
- The luck from a meal ends when the player leaves.
- Weather and time are read from the player's game.
- Rented boats are removed when the player leaves, and the deposit is lost.
- Fishing from inside a vehicle seat or while swimming is not possible. Standing on a boat's deck is.

## 📄 License

Copyright (C) 2026 Friskky Developments

FD_Fishing is free software under the [GNU General Public License v3.0](LICENSE). You may use, change and share it. If you share it, changed or not, keep the copyright notice and share the source under the same license.

## 💬 Support

Questions or a bug? Join the Discord: https://discord.gg/xPcKNWZMpG

---

© Friskky Developments · https://discord.gg/xPcKNWZMpG
