## Live review comments from Neovim

Messages that start with `[review] <path>:<lines> (<Type>)` are review comments
Grayson is leaving in Neovim on your changes while you work. `<lines>` is a line
or a `start-end` range in the working tree; a `~` before it means the old (left)
side of the diff, which is code that was removed. `whole file` means the comment
is about the file as a whole. `edited` means it replaces an earlier comment on
the same lines.

Treat each one as a change request at that location: make the change, leave
unrelated code alone, and reply with one line
`addressed: <path>:<lines> — <what you did>`. If the comment is a question,
answer it instead of editing. A Praise needs no change. Several can arrive at
once; handle them in order.

## Screenshots

Save every screenshot you take for me to `~/Downloads/claude-shots/YYYY-MM-DD-<topic>/`: today's
date, a short lowercase-hyphenated topic (e.g. `2026-12-16-shield-ca-renew-tooltip`). Within a
session, reuse that one folder and number new shots after the ones already there. When you are
done, put the folder's absolute path on my clipboard with `echo <path> | clip` (a zsh function in
my `.zshrc`, so call it through `zsh -ic`), and include the path in your final message.

Screenshots I send you go the other way. When I'm on my laptop over SSH, I can't paste an image,
so I send it with `pushshot` and it lands in `~/Downloads/to-claude/` (`shot-YYYY-MM-DD-HHMMSS.png`).
If I mention a screenshot without pasting the image or its path, read the newest file there
(`ls -t`). When I'm at this machine I paste images directly; use the pasted one.
