<img src="docs/logo.png" alt="LastCast logo" width="96" align="right">

# LastCast

A small Holy Priest helper for **WoW Forever** that gets the most out of the
**Litany of Light** talent:

> When you cast a healing spell, gain Mana equal to 10% of the base cost of the
> spell if your previous heal was a different spell.

LastCast shows the heal you just cast, so you always know what *not* to cast
next. Alternating heals builds a streak, which comes with ranks, sounds, a fight
summary and achievements.

<p>
  <img src="docs/in-game.png" alt="LastCast in game with an achievement pop-up" width="600">
</p>

<p>
  <img src="docs/frame.png" alt="Last heal frame with streak and icon row" width="300">
  <img src="docs/achievement.png" alt="Achievement pop-up" width="300">
</p>

<p>
  <img src="docs/settings.png" alt="Settings window" width="400">
  <img src="docs/achievements.png" alt="Achievements tab" width="400">
</p>

## Features

- **Last heal frame.** Shows your last heal and your current streak. Casting the
  same heal twice in a row breaks the streak.
- **Icon row.** Pick your own heals. Every heal you can cast next is lit, and the
  one you just cast is dimmed. Drag spells from your spellbook onto it and drag
  icons to reorder them.
- **Streak ranks.** Chant (5), Psalm (10), Hymn (20), Choir (35) and Litany
  Master (50), each with its own colour and sound.
- **Fight summary.** A grade from S to D after long fights and boss fights.
- **Achievements.** 57 of them: streaks, fights, lifetime totals, endgame
  dungeons and raids, and a few secret ones.
- **Talent detection.** By default LastCast only shows when you have Litany of
  Light. You can also set it to always or never show.
- **Settings window.** Flat, minimal design. Open it with `/lastcast`, from
  the minimap button or by right-clicking the frame. It's also listed under
  Options > AddOns.

## Installation

1. Download `LastCast-x.y.z.zip` from the
   [Releases](../../releases) page.
2. Extract it into `World of Warcraft/_forever_/Interface/AddOns/`, so that you
   end up with `AddOns/LastCast/LastCast.toc`.
3. Restart the game, or `/reload` if you're updating.

## Commands

`/lastcast` and `/litany` both work.

| Command | What it does |
|---|---|
| `/lastcast` | Open the settings window |
| `/lastcast on / off / auto` | Always show, never show, or only with the talent (default) |
| `/lastcast icons` | List your icon row |
| `/lastcast icons add / remove <spell>` | Add or remove an icon |
| `/lastcast icons on / off / clear / default` | Show, hide, empty or restore the icon row |
| `/lastcast sound on / off` | Streak sounds |
| `/lastcast minimap on / off` | Minimap button |
| `/lastcast animations on / off` | Number pop, rank-up flash, floating text |
| `/lastcast summary on / off` | Fight summary after combat |
| `/lastcast summary long / all` | Summary only after long (30s+) or boss fights, or after every fight |
| `/lastcast popups on / off` | Achievement pop-ups |
| `/lastcast achievements` | Open the achievements tab |
| `/lastcast lock / unlock` | Lock or move the frame |
| `/lastcast status` | Current settings and talent detection |
| `/lastcast issue` / `github` | Link to report a bug, or to this page |
| `/lastcast reset` | Reset your current streak |
| `/lastcast reset all` | Reset progress and achievements, or everything |
| `/lastcast list / add <spell> / remove <spell>` | Manage tracked heals |

## FAQ

**The frame doesn't show up.**
In the default *auto* mode, LastCast only shows on a priest with Litany of Light
learned. Check `/lastcast status`, or use `/lastcast on` to always show it.

**A heal isn't counted.**
Add it with `/lastcast add <spell name>`.

**Does it work on non-English clients?**
Not yet. Spells and the talent are matched by their English names.

## Reporting bugs

Open an [issue](../../issues). In game, "Report an issue" at the bottom of the
settings window (or `/lastcast issue`) gives you the link. Include your class,
spec, LastCast version (shown in the settings window), what you did, and the Lua
error if there was one (`/console scriptErrors 1` shows errors in game).

## Credits

- [Inter](https://rsms.me/inter/) by Rasmus Andersson, under the SIL Open Font
  License 1.1 (see `Fonts/Inter-LICENSE.txt`).
- LibStub, CallbackHandler-1.0, LibDataBroker-1.1 and LibDBIcon-1.0. These are
  the standard WoW addon libraries and are bundled unchanged under their own
  licenses.

## License

The LastCast code is released under the MIT License (see `LICENSE`). The
bundled fonts and libraries keep their own licenses.
