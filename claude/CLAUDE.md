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
