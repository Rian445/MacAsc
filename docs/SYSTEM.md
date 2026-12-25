# 🎛️ System Switches User Manual

The **System** tab (`⌘4`) has four switches for the Mac itself. Mac ASC remembers them and turns them back on the next time it opens.

---

## 1. Hide Menu Bar Icons

Hides every icon to the **left** of a divider in the menu bar. Icons on the right stay.

1. Turn on **Hide menu bar icons**. A divider (a thin line) appears in the menu bar.
2. On macOS 27, allow Mac ASC under **System Settings → Privacy & Security → Accessibility**. It needs this only to see which icons are left of the divider. Then click **Hide**.
3. Hold `⌘` and drag icons across the divider to choose which ones hide.
4. Click the divider, or **Show** on the System page, to bring the hidden icons back for a while. Click again to hide them.

**Show divider** hides the divider itself too. The icons stay hidden, and you can still show them from the System page.

- On macOS 27, Apple's own icons (Wi-Fi, battery, clock and so on) always stay. An app with icons on both sides of the divider stays as well.
- macOS 27 has no public way to hide icons, so an update from Apple could stop this from working. The switch then says so.
- Quitting Mac ASC brings every icon back.

## 2. Keep Awake

Keeps the Mac and its screen from going to sleep on their own. Closing the lid or choosing Sleep in the Apple menu still works.

## 3. Show Hidden Files

Shows files that Finder normally hides, such as `.zshrc`. Finder only reads this setting when it starts, so it restarts and reopens its windows. If Finder is busy, for example copying files, nothing is changed and you can try again later.

## 4. Mute Microphone

Mutes every microphone, and mutes it again if an app turns it back up or you connect a new one. Turning the switch off, or quitting Mac ASC, gives each microphone its earlier setting back.

Some microphones can't be muted by the Mac, such as an iPhone used as a microphone. They are listed under the switch, because apps could still use them.
