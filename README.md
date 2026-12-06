# Penpals

A World of Warcraft: Forever addon. It adds a saved list of mail recipients (your own characters
and your friends') next to the mailbox **To:** box, with each name in its class color.

## Install

Download the latest zip from [Releases](../../releases) (or CurseForge, once published) and copy the
`Penpals` folder into `World of Warcraft/_forever_/Interface/AddOns/`.

Installing straight from this repository also works (rename the folder to `Penpals`). The version
then shows as `@project-version@` because only release zips have it filled in.

## Use

- At a mailbox, click the arrow next to **To:** and pick a name.
- **+ New Pen Pal** at the top of that list opens the Penpals window beside the mailbox. If you've
  already typed a name in **To:** that isn't saved, it's filled in for you.
- `/penpals` (or Options → AddOns → Penpals) opens the list: type a full name (first name and
  surname, e.g. `Stuper Bonkbolt`) and **Save**. **Use target** fills in the name and class of the
  player you have targeted.
- The class is optional. Penpals looks the name up in your target, group, guild and friends lists
  and picks the class when it finds them. Otherwise click a class icon, or leave it blank: the class
  is filled in and saved the first time Penpals sees that character. A class you pick yourself is
  never changed.
- Characters you log in on are added automatically (you can turn this off).

## Sharing the list across accounts (not tested)

WoW saves addon data separately for each account folder (`WTF/Account/<ACCOUNT>/SavedVariables`),
and addons can't read or write files themselves. To share one list, quit WoW, back up both folders,
delete the second account's `SavedVariables` folder and replace it with a link to the first's:

- Windows (Command Prompt run as administrator):
  `mklink /D "C:\...\_forever_\WTF\Account\ACCOUNT2\SavedVariables" "C:\...\_forever_\WTF\Account\ACCOUNT1\SavedVariables"`
- macOS: `ln -s ".../_forever_/WTF/Account/ACCOUNT1/SavedVariables" ".../_forever_/WTF/Account/ACCOUNT2/SavedVariables"`

This shares **every** addon's account-wide settings, not just Penpals'. Link the folder, not the
single `Penpals.lua` file: WoW replaces that file when it saves, which can break a link to the file.
If both accounts are logged in at the same time, whichever logs out last overwrites the other's changes.

## Releasing

Releases are built by the [BigWigs packager](https://github.com/BigWigsMods/packager) in
`.github/workflows/release.yml`.

1. Add the new version's notes to `CHANGELOG.md` and commit.
2. Tag and push: `git tag -a v1.0.1 -m "v1.0.1" && git push origin v1.0.1`.

The workflow builds the zip and creates a GitHub release. It also uploads to CurseForge once:

- the repository has a secret named `CF_API_KEY` (Settings → Secrets and variables → Actions), and
- `Penpals.toc` has a `## X-Curse-Project-ID: <id>` line (the id is in the "About Project" box on
  the CurseForge project page).

The CurseForge project description lives in `curseforge/description.md` and the logo in `assets/`.
These aren't uploaded automatically; paste or upload them on the CurseForge project page.
