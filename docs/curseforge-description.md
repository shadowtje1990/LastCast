## Never waste a Litany of Light proc again

**LastCast** is a small Holy Priest addon built around the **Litany of Light** talent:

> *When you cast a healing spell, gain Mana equal to 10% of the base cost of the spell if your previous heal was a different spell.*

LastCast shows which heal you cast last, so you always know which heal **not** to cast next. Keep alternating your heals to build a streak, earn ranks and unlock achievements.

### What it does

- **Last heal frame:** shows your last heal and your current streak. The border turns green while you cast a different heal and red when you're about to repeat the same one.
- **Icon row:** choose your own heals. Every heal you can safely cast next is lit, and the one you just cast is dimmed with a red border. Drag spells in from your spellbook and drag icons to change their order.
- **Streak ranks:** Chant (5), Psalm (10), Hymn (20), Choir (35) and **Litany Master** (50). Each rank has its own colour, flash and sound. Breaking a streak gives a small shake.
- **Fight summary:** after long fights and boss fights you get a short card with a grade from S to D, your number of heals and repeats, your best run and the fight length. You can set it to show after every fight, or turn it off.
- **57 achievements** in five categories: Streaks, Fights, Lifetime, Dungeons & Raids, and Fun. They include endgame dungeons and raids and several secret achievements to discover. Each character has its own progress, and achievements pop up when you unlock them.
- **Talent detection:** in *Auto* mode, LastCast only shows when you have Litany of Light learned. You can also set it to *Always* or *Never*.
- **Settings window:** a clean, flat window with a dark theme. Open it with `/lastcast`, the minimap button, by right-clicking the frame, or from Options > AddOns.
- **Lightweight:** no combat log parsing, just your own spell casts.

### Commands

`/lastcast` (or `/litany`) opens the settings window. Some useful extras:

| Command | What it does |
|---|---|
| `/lastcast on / off / auto` | Always show, never show, or only with the talent |
| `/lastcast achievements` | Open the achievements tab |
| `/lastcast summary long / all` | Fight summary only after long or boss fights, or after every fight |
| `/lastcast lock / unlock` | Lock or move the frame |
| `/lastcast add <spell>` | Track an extra heal |
| `/lastcast reset all` | Reset your progress and achievements, or everything |
| `/lastcast issue` | Get the link to report a bug |

Type `/lastcast help` for the full list.

### FAQ

**The frame doesn't show up.**
In *Auto* mode, LastCast only shows on a priest who has Litany of Light learned. Check `/lastcast status`, or set it to *Always*.

**A heal isn't counted.**
Add it with `/lastcast add <spell name>`.

**Does it work on non-English clients?**
Not yet. Heals and the talent are matched by their English names.

### Feedback & source

Found a bug or have an idea? Click **Report an issue** at the bottom of the settings window, or open an issue on [GitHub](https://github.com/shadowtje1990/LastCast/issues). Please include your LastCast version (shown in the settings window) and the Lua error if there was one.

Source code: [github.com/shadowtje1990/LastCast](https://github.com/shadowtje1990/LastCast)

### Credits

Uses the [Inter](https://rsms.me/inter/) font by Rasmus Andersson (SIL Open Font License) and the LibStub, CallbackHandler, LibDataBroker and LibDBIcon libraries.
