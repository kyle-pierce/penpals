# Penpals

A World of Warcraft: Forever addon. It keeps a list of pen pals (your own characters and your
friends') next to the mailbox **To:** box, with each name in its class color.

<p>
  <img src="assets/screenshots/mailbox-menu.png" alt="Pen pal list next to the mailbox To: box" height="320">
  <img src="assets/screenshots/penpals-window.png" alt="Penpals window beside the mailbox" height="320">
</p>

## Install

Download the latest zip from [Releases](../../releases) (or CurseForge, once published) and copy the
`Penpals` folder into `World of Warcraft/_forever_/Interface/AddOns/`.

Installing straight from this repository also works (rename the folder to `Penpals`). The version
then shows as `@project-version@` because only release zips have it filled in.

## Use

- At a mailbox, click the arrow next to **To:** and pick a name.
- Or start typing in **To:**. Pen pals whose name starts with what you've typed come first in the
  game's suggestions, in their class colors, followed by the game's usual friends and guildmates.
- **Add pen pal...** at the bottom of that list asks for a name and, optionally, a class, then
  saves it and puts it in **To:**. If you've already typed a name in **To:** that isn't saved, it's
  filled in for you. **Manage pen pals...** opens the Penpals window beside the mailbox.
- `/penpals` (or Esc → Options → AddOns → Penpals) opens your list of pen pals. **Add pen pal** at the
  bottom opens the same dialog, with the player you have targeted filled in. Click a name to edit it,
  or right-click it for **Edit** and **Remove**.
- Right-click a pen pal for **Set note** to jot down who they are ("enchanter", "owes me 5g"), up to
  48 letters like a friend note. The note shows at the bottom of their tooltip in the Penpals window or the
  **To:** list. Clear the text to remove it.
- The class is optional. Penpals looks the name up in your target, group, guild and friends lists
  and picks the class when it finds them. Otherwise click a class icon, or leave it blank: the class
  is filled in and saved the first time Penpals sees that character. A class you pick yourself is
  kept until Penpals sees that character, then the game's class is used.
- Penpals checks that each pen pal is a real character. Someone you add by name shows in a quieter
  color until Penpals sees them: logged in on, targeted, nearby, in your group, guild, friends or
  /who, talking in chat, or receiving your mail. If mail to a name bounces because no one has it,
  the name turns gray with a warning icon so you can fix the spelling. Click a pen pal who
  hasn't been seen and use **Look online** to check for them with /who.
- With the game's controller UI on, the d-pad moves through the Penpals window, its menus and the
  add popup. A on a pen pal opens the menu with **Edit**, **Set note** and **Remove**, B closes, and
  the triggers move between Penpals and the mailbox. The game doesn't allow this in combat, and
  Penpals only takes the controller back after a fight if it had it before.
- Pen pals belong to the ruleset you added them on, and only show on characters of that ruleset.
- Characters you log in on are added as pen pals automatically. Turn this off in Esc → Options → AddOns → Penpals.
  The Penpals window marks the character you're playing with *(this character)*; the **To:** list
  leaves it out, since you can't mail yourself.

## Releasing

Releases are built by the [BigWigs packager](https://github.com/BigWigsMods/packager) in
`.github/workflows/release.yml`.

1. Add the new version's notes to `CHANGELOG.md` and commit.
2. Tag and push: `git tag -a v1.0.1 -m "v1.0.1" && git push origin v1.0.1`.

The workflow builds the zip and creates a GitHub release. It also uploads to CurseForge once:

- the repository has a secret named `CF_API_TOKEN` (Settings → Secrets and variables → Actions), and
- `Penpals.toc` has a `## X-Curse-Project-ID: <id>` line (the id is in the "About Project" box on
  the CurseForge project page).

The CurseForge project description lives in `curseforge/description.md`, and the logo and screenshots in `assets/`.
These aren't uploaded automatically; paste or upload them on the CurseForge project page.
