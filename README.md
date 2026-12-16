# Trusts2

Build trust loadouts in an in-game window, then call a whole loadout with one click or one command.

- See every trust you've learned. Sort by **role**, **job** or **A-Z**, and filter by Tank, Melee, Ranged, Caster, Healer, Support, Special or Unity (UC).
- Make as many loadouts as you want, each with **1 to 5 trusts**. A party holds 6, so that's room for you alone or you plus friends.
- Hover any trust to read **how it fights**: when it holds TP, whether it skillchains or magic bursts, its key spells, and which trusts it works best with. (Notes are summarized from [BG-Wiki](https://www.bg-wiki.com/ffxi/Category:Trust).)
- Summoning knows your trust limit (3, 4 or 5) and leaves room for real players in your party.
- Trusts that aren't in the loadout are sent home first. Trusts already out stay out.

By Linktri @ Asura. Built on [Trusts](https://github.com/from20020516) by from20020516.

## Install

1. Put the `Trusts2` folder in `Windower\addons\`.
2. If you use the old Trusts addon, unload it first: `//lua unload trusts`. (Both use `//tru`.)
3. `//lua load trusts2`

**Your old Trusts sets come with you.** The first time Trusts2 loads, it copies the sets the old addon saved
(in `addons\Trusts\data\settings.xml`) into loadouts. Nothing in the old addon is changed.

## The window

Click the gold **Trust** button (it starts in a row with the Hub, EB2 and SB buttons, above the compass), or type `//tru`.
Drag the button to move it; drop it next to the Hub, EB2, SB or DI button and it snaps flush beside, above or below it. Drag the window's title bar to move the window.

| To do this | Do this |
|---|---|
| Add a trust to the loadout | Click it in the list |
| Take it out again | Click it in the list again (trusts in the loadout are shaded gold) |
| Change the order | Click a slot, then another slot, to swap them |
| Remove a trust | Right-click its slot |
| Read how a trust fights | Hover it (in the list or a slot) |
| Change loadout | `<` and `>`, or scroll over the loadout name |
| Turn pages | `<` and `>` by the page number, or scroll over the list |

Trusts are called **left to right**. Put your tank first so it grabs hate.

The buttons along the top:

- **New** makes an empty loadout. Type a name, then press Enter or click **OK**.
- **Rename** (or click the loadout name) renames this loadout.
- While you're typing a name, **Cancel**, Esc or a right-click anywhere in the window backs out.
- **Copy** makes a copy you can change.
- **Delete** deletes this loadout. Click it twice to be sure.
- **Save Party** puts the trusts in your party right now into this loadout.
- **Summon** calls this loadout.

Under the slots you can see how many trusts you can call right now. A slot marked **no room** won't be
called (you're at your trust limit, or real players are filling the party).

## Commands

| Command | What it does |
|---|---|
| `//tru` | Open or close the window |
| `//tru <loadout>` | Summon a loadout (for macros: `/console tru omen`) |
| `//tru save <name>` | Save the trusts in your party as a loadout |
| `//tru list` | List your loadouts |
| `//tru check` | List the trusts you haven't learned |
| `//tru random` | Summon random trusts |
| `//tru stop` | Stop summoning |
| `//tru button` | Show or hide the Trust button (**[Btn]** in the window's title bar does the same) |
| `//tru button lock` / `unlock` | Stop the button from being dragged (clicking still opens the window) |
| `//tru button reset` | Move the button back to its starting spot |
| `//tru help` | Show the commands |

`//trusts2` and `//t2` work too.

## Settings

Saved in `data\settings.xml` for each character. This file is yours: it isn't in the repo, so pulling
updates never touches it.

| Setting | What it does |
|---|---|
| `wait\aftercast` | Seconds between one trust landing and casting the next (3) |
| `wait\retr` | Seconds after sending one trust home (1.25) |
| `wait\retrall` | Seconds after sending all trusts home (3) |
| `wait\timeout` | If a cast doesn't land in this many seconds, skip to the next trust (15) |

## Tests

`pip install lupa`, then from this folder:

```
python tests/run.py tests/test_core.lua
python tests/run.py tests/ui_smoke.lua
python tests/run.py tests/main_smoke.lua
```

## License

MIT (see `LICENSE`). `Trusts2.lua` grew out of from20020516's Trusts and keeps its BSD notice at the top of the file.
