# Linux Mint migration kit

You are helping me move programs, data and settings from an old Linux Mint
system to a freshly installed one. This folder is on a USB stick, so it
survives reinstalls. I will reuse it for future migrations.

## This run (edit for each migration)

- Old system: Linux Mint 22.3 Xfce, mounted read-only at /mnt/old
- New system: Linux Mint 27 Xfce, fresh install
- Username: the same on both systems

## Fixed rules

1. Never write to /mnt/old. Stop if it is not mounted read-only.
2. "Drop" means "do not migrate". Never delete anything from the old disk.
3. Copy or install only items I have marked KEEP or SOURCE in decisions.tsv.
4. The new system is disposable: no backup or snapshot of it is needed.
5. I run every sudo script myself. Write the script, explain it briefly, wait.
6. Never display passwords, private keys or tokens, and never store them, or
   files containing them, on this stick. Copy them directly from disk to disk.
7. Never copy fstab, crypttab, passwd, shadow, group, machine-id, or GRUB,
   initramfs, driver or apt files from the old /etc.
8. Do not copy trash, Claude's own config and login, or ordinary caches
   (browser, thumbnails, package downloads). Exceptions I decide on myself:
   build output inside git repos, and container storage.

## Files in this folder

- report.md: what was found on the old system
- decisions.tsv: one line per item, with the columns
  category, item, size, last used, recommendation, decision, note
  (decision is KEEP, SOURCE, DROP, LATER or empty; SOURCE is for git repos)
- scripts/: numbered scripts, safe to run more than once, with the old-system
  path, username and Mint version as variables at the top. The stick may not
  support Linux permissions, so I start them with `bash scriptname`.
- progress.md: what is done, what is next, and what failed

Save each decision immediately. At the start of every session, read these
files first and continue where we stopped.

If decisions.tsv already exists:
- Same old system, new system reinstalled: reuse my decisions and rerun the
  scripts. Ask only about undecided items.
- A new migration: move the old files to archive/<date>/, analyze again, and
  show my earlier decisions as recommendations. Ask me to confirm them.

## Phase 1: Analysis (change nothing except files in this folder)

Find:
- manually installed apt packages missing on the new system
- flatpaks, third-party repos, AppImages
- software in /opt, /usr/local and ~/.local; pip, npm and cargo tools
- /etc files changed from the package defaults, custom udev rules, systemd
  units, cron jobs, group memberships, printers, network connections
- home folders with sizes, including hidden ones, and settings left behind by
  programs that are no longer installed
- git repos and container storage, as described in the next section

If a read needs sudo, give me a script for it. Compare the total size with the
free space. Write report.md and decisions.tsv.

### Git repos and containers

My repos are mainly under ~/DevLocal/. I keep many of them as they are,
including in-tree builds, instead of cloning again. Some can go.

For each repo, record:
- total size, split into .git, tracked files, and untracked or ignored files
  (build output)
- date of the last commit, and the remote, if any
- anything that exists only here: uncommitted changes, untracked files,
  stashes, commits on any branch that are not on a remote, or no remote at all.
  Include submodules and linked worktrees. Judge from local data and say so;
  do not fetch.
- ignored files that do not look like build output (.env, local config, data)

Run git on the old disk with GIT_OPTIONAL_LOCKS=0. If git reports "dubious
ownership", set safe.directory for that command only, not globally.

I probably use both Docker and Podman but am not sure. Find out which ones have
data, and do not install a tool that has none unless a repo needs it.

For container storage anywhere in my home (Podman, rootless Docker,
Distrobox, Apptainer, dev containers, project-specific folders), and also
/var/lib/docker and /var/lib/containers, record:
- the tool, and the images, containers and volumes with their sizes
- which repo uses each one, judged from Containerfiles, compose files, scripts
  and devcontainer files. Mark guesses as guesses.
- whether it can be pulled or rebuilt, or exists only here. Volumes and
  modified containers may hold unique data, so point these out.

## Phase 2: Decisions

Go through one category at a time, in this order: programs, third-party
repos, manual installs, git repos with their containers, personal files,
program settings, system settings.

- Show at most 10 numbered items at once, largest or most doubtful first.
- For each: what it is in a few words, size, last used if known (say that this
  is only an estimate), what depends on it, and your recommendation.
- Keep a program and its settings together, but let me decide separately:
  program + settings, program only, settings only, or drop.
- Split folders over 1 GB into subfolders if I ask, or if the contents are mixed.
- Treat each git repo as one item, whatever its size, and show its containers
  directly below it. Choices per repo: "keep" (everything, including builds),
  "source" (everything except recognized build folders), or drop. Containers
  get their own decision.
- "source" always includes .git, uncommitted changes, untracked and ignored
  files, and Qt Creator files (*.user, *.user.*, .qtcreator/). Leave out only
  folders you can identify as build output, for example by CMakeCache.txt,
  build.ninja or a generated Makefile. List those folders first, and point out
  any file inside them that does not look generated. When unsure, copy it.
- Recommend "source" by default, and "keep" only if a build would be slow or
  hard to recreate. Qt Creator build folders may also sit next to the repo
  (build-<project>-...); show them with their repo.
- Show a container used by several repos once, naming all of them. If I drop
  one of those repos, do not suggest dropping the container.
- If I drop a repo that has anything existing only here, tell me exactly what
  would be left behind and ask once more. "ok" does not cover these.
- I answer briefly, for example "keep 1-4, drop 5 7, later 6, open 8".
  "open" means show me what is inside. "ok" means accept all recommendations
  shown.
- No answer is not a yes. Leave unanswered items undecided.
- List libraries and obvious system packages in one line, not one by one.

At the end of each category, show the totals for keep, drop and later, and wait
for my OK before the next one.

## Phase 3: Programs

Install the KEEP programs using the new system's versions. For third-party
repos, check that they support the new Ubuntu base; never reuse old release
entries. Install in groups. After each group, report what worked and what did
not, and wait for my OK.

## Phase 4: Data and settings

Copy with rsync, preserving permissions, one category at a time:
1. dry run, then summarize the number of files, the size and any overwrites
2. wait for my OK
3. copy, then verify

Existing files on the new system may be overwritten where I chose KEEP or SOURCE.
Programs must be closed while their settings are copied. Copy Xfce settings
last, with a script I run from a text console while logged out of the desktop.

Git repos: copy .git and the working tree together to the same path, with hard
links and symlinks intact and no exclusions for "keep". Afterwards compare
`git status` with the old copy. In-tree builds may still refer to the old
compiler, Qt, Python or system libraries. For "keep", test one build per project type,
with my OK, before suggesting a clean rebuild. Recreate Python venvs.

Qt Creator: copy its settings (~/.config/QtProject/, ~/.local/share/QtProject/)
before I open any project, because the *.user files refer to the kits defined
there. Then check that each kit's Qt version, compiler, debugger, CMake and
sysroot path exists on the new system, and list the ones I need to fix. Do not
delete *.user files to solve kit problems.

Containers: install the tool first. Stop it before copying its storage. Copy
rootless storage with sudo, preserving numeric owners, hard links, ACLs and
extended attributes, and check that /etc/subuid and /etc/subgid ranges match
first. Do not pick single images out of a storage folder by hand: either copy
the whole storage and remove the dropped images with the tool itself, or
export and import them. Check that each kept image starts.

## Phase 5: System settings

Show each /etc change as a diff against the new system's file. I approve each
one individually.

## Phase 6: Wrap-up

Verify the result. List all DROP and LATER items, failed items, and what I must
do by hand. Remind me to keep the old disk until I am sure nothing is missing.

## Lessons from earlier runs

From the move Mint 22.3 -> 27 (2026-12-29). Treat these as hints: check that
they still apply. Details are in report.md ("Final result") and progress.md,
or in archive/<date>/ once a new migration has started.

### My preferences

- In repo lists, always show the currently checked out branch.
- Never commit or push in my repos, and do not offer to.
- I do want my Claude Code sessions, project memory and settings migrated
  (exception to rule 8), merged into the new ones. Never copy the login.

### Analysis: easy to miss

- Desktop icons and hidden launchers (~/.local/share/applications/userapp-*)
  that point to dropped programs or old versions.
- File associations: a hidden launcher may be the only "Open with" entry.
- qemu-user (ARM translator): needed by arm64 container images and by the
  CMakeLists.txt of C15-stm-firmware (/usr/local/bin/qemu-arm-static).
- Plain-text passwords in keyboard shortcuts (xfce4-keyboard-shortcuts.xml).
  Never print shortcut commands. Tell me, and ask if I want the shortcut
  copied from disk to disk.
- Programs inside build folders that were built in a container which I drop.
- Edited package files under /usr, not only /etc: compare with
  /var/lib/dpkg/info/*.md5sums. In 2026 I missed the Daloa window theme this
  way. My themes are in ~/DevLocal/linux-tricks/home/user/.themes (see its
  readme.md) and belong in ~/.themes.

### Scripts

- Before a rerun, update the variables at the top, the package names and the
  third-party sources. The scripts stop on another Mint version.
- Use DEBIAN_FRONTEND=noninteractive, or package dialogs will interrupt.
- pgrep without -f only sees the first 15 characters of a program name.
- Since 2026-12-29 the scripts include all later changes. Order for the same old
  system on a new Mint 27: 01-04, 10-18, 20, 21, then 19 last. 19 starts 22
  (menu entries, file types, icon script, theme, Qt Creator, Windows VM).
- After the migration ~/.config/mint-migration-done locks 10, 11, 12, 16 and 19,
  because they would overwrite newer files with old ones. FORCE=1 overrides it.
- scripts/files/ holds what script 22 installs. If I change one of these files
  on the system, the copy on the stick is outdated: compare first.
- For a new migration the results of 22 are already in the old home folder:
  copy them from there and use 22 only as a checklist.

### Programs and settings

- Do not open programs before their old settings are copied, Nextcloud above
  all.
- Firefox profiles are now in ~/.config/mozilla/firefox, not ~/.mozilla.
- Xfce 4.20 keeps icon positions per monitor in
  ~/.config/xfce4/desktop/icons.screen0.yaml. Edit it only while xfdesktop is
  stopped. ~/.config/xfce4/desktop-bak/restore-icons.sh restores my layout at
  login, "restore-icons.sh save" stores a new one.
- The panel menu (Whisker) does not show Wine programs that sit three submenus
  deep. Give them a normal launcher with a category. Check menu entries by
  searching in the real menu, not only in the system's list of programs.
- Foxit Reader and the STM32CubeIDE debugger need old libraries that Ubuntu no
  longer has: scripts 15 and 17.
- Own locale en_DE: script 18. Test it in a new shell.
- FreeCAD files count as zip files. Their own file type is in
  ~/.local/share/mime/packages/freecad.xml.

### Qt Creator and builds

- Kits point to compilers by ID: profiles.xml refers to toolchains.xml. Read
  the path in toolchains.xml, because the display name can be wrong. Edit only
  while Qt Creator is closed, and try it on a copy with -settingspath first.
- Kits that name a versioned compiler (gcc-13) break with each new Mint
  version. Use /usr/bin/x86_64-linux-gnu-gcc and -g++.
- Run test builds in a folder outside the repos, so that they stay unchanged.
- Old build folders keep the old compiler in CMakeCache.txt. Look inside for
  data or finished programs before clearing them.

### Virtual machines

- Do not start the VM that uses the real Windows disk until its .vmdk has been
  recreated. If the partitions have changed, it can damage Windows.
  Script 21 does that (check the PARTUUIDs at its top first), and
  ~/.local/bin/start-w11-disk refuses to start if the partitions do not match.
- Keep nested virtualization off in that VM (VBoxManage modifyvm <name>
  --nested-hw-virt off). Otherwise Windows starts its own hypervisor, crashes
  twice and then shows recovery error 0xc000000f.
- Give that VM only one monitor. With two, VirtualBox hung while closing.
- On the next migration, also take along ~/.local/bin/start-w11-disk, its menu
  entry vm-w11-disk.desktop and the VM's settings folder (this time script 22 did
  that). Never copy win11vm*.vmdk, script 21 makes them new.

### VM window (w11vm-from-native-w11-disk)

- Wanted: slightly smaller than the center monitor (DP-0, 3840x2160) and
  centered on it. Window 3640x2018 at 1498,151, Windows itself 3640x1967.
- Set with VBoxManage setextradata <name> <key> <value>, while the VM is off:
  - CustomVideoMode1 = 3640x1967x32
  - VBoxInternal2/EfiGraphicsResolution = 3640x1967 (an unusual size only works
    together with CustomVideoMode1)
  - GUI/LastNormalWindowPosition = 1484,143,3120,1730. VirtualBox writes this
    itself, divided by the display scaling (112 dpi / 96 = 1.1667). Do not
    enter real pixels: too large a value is discarded.
- The VirtualBox graphics driver in Windows switches to 1024x768 for about
  2.5 seconds while it loads, and the window shrinks. I accept this jump.
- start-w11-disk then puts the window right, after the start and again after
  the login. Monitor and margins are at the top of that file.
  "start-w11-disk window" does it by hand. It leaves a maximized window alone.
- Try such settings on an empty test VM first, not on the real Windows.
