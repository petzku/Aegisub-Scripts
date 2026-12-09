-- Copyright (c) 2022 petzku <petzku@zku.fi>

export script_name =        "Noter"
export script_description = "Add a 'note' comment block at the end of the current line"
export script_author =      "petzku"
export script_namespace =   "petzku.Noter"
export script_version =     "0.6.0"

-- TODO: arbitrary pre/postfix support
PRE = "@ED "
POST = " -p"

MARKERS = {"ED", "TM", "TLC", "TS", "ST", "QC"}

-- cycling through markers
_iof = (k) ->
    for i, v in ipairs MARKERS
        if v == k then return i
    return 0
_next_marker = (current) -> MARKERS[(_iof(current) % #MARKERS) + 1]


-- filter out duplicates—this is kinda hacky
_filter_dupes = (tbl) ->
    tmp = {}
    for p in *tbl
        tmp[p] = p
    ret = {}
    for k, _ in pairs tmp
        table.insert(ret, k)
    ret


add_note = (line, pre, post, idx = #line.text+1) ->
    beg, den = line.text\sub(1, idx-1), line.text\sub(idx)
    line.text = beg .. "{#{pre}#{post}}" .. den
    if aegisub.gui and aegisub.gui.set_cursor
        aegisub.gui.set_cursor idx + 1 + #pre
    line

cycle_note = (line, old, start) ->
    new = _next_marker old
    line.text = line.text\sub(1, start+1) .. new .. line.text\sub(start + 2 + #old)
    -- adjust cursor if necessary
    if aegisub.gui and aegisub.gui.set_cursor and aegisub.gui.get_cursor and #new != #old
        aegisub.gui.set_cursor aegisub.gui.get_cursor! + #new - #old
    line

-- cycle the note at active cursor position.
-- returns new line if replaced, or nil if no replacement was done.
try_cycle_note = (sub, line, curpos) ->
    st, en = 1, 1
    while st
        st, en, match = line.text\find "(%b{})", en
        break unless st
        -- must have a @role note
        continue unless match and "{@" == match\sub 1,2
        -- cursor inside comment; cursor is "left of" the index, so =st is immediately left of the block
        continue unless st < curpos and curpos <= en

        old = match\sub(3)\match "^%S+"
        return cycle_note line, old, st
    nil

main = (sub, _, act) ->
    line = sub[act]

    -- if there is a comment at line-end: cycle its marker instead
    -- if you want to add multiple comments, you can separate them with spaces
    cycled = try_cycle_note sub, line, #line.text if (line.text\match "@") and ("}" == line.text.sub -1)
    if cycled
        sub[act] = cycled
    else
        sub[act] = add_note line, PRE, POST

at_cursor = (sub, _, act) ->
    line = sub[act]
    curpos = aegisub.gui.get_cursor!

    -- if selection is within a note, cycle the @ marker
    cycled = try_cycle_note sub, line, curpos if (line.text\match "@")
    if cycled
        sub[act] = cycled
    else
        -- otherwise, insert a new note at current position
        sub[act] = add_note line, PRE, POST, curpos


_remove_at_notes = (line) ->
    line.text = line.text\gsub "%b{}", (block) -> "" if "{@" == block\sub 1,2
    line
_remove_all_notes = (line) ->
    line.text = line.text\gsub "%b{}", (block) -> "" unless (block\match "\\") or (block\match "%*")
    line

remove_notes = (sub, _, act) ->
    line = sub[act]
    sub[act] = if line\match "{@"
        _remove_at_notes line
    else
        _remove_all_notes line


cycle_marker = (sub, sel) ->
    for i in *sel
        line = sub[i]
        line.effect = _next_marker(line.effect)
        sub[i] = line

copy_marker = (sub, sel) ->
    -- Copy any @'s from the line into the effect field
    -- If none present, call cycle_marker instead
    for i in *sel
        line = sub[i]
        pings = {}
        for p in line.text\gmatch "[@/]([A-Z]+)"
            table.insert(pings, p)
        if #pings == 0
            cycle_marker sub, sel
        else
            pings = _filter_dupes(pings)
            line.effect = table.concat(pings, '/')
            sub[i] = line

if aegisub.gui and aegisub.gui.get_cursor
    aegisub.register_macro "#{script_name}/Add note", "Add a 'note' comment block at cursor position, or cycle its @ marker if already present", at_cursor
else
    aegisub.register_macro "#{script_name}/Add note", "Add a 'note' comment block at the end of the current line, or cycle its @ marker if already present", main
aegisub.register_macro "#{script_name}/Remove notes", "Remove all inline notes from the active line. First run removes anything starting with @, second run removes everything but tags", remove_notes
aegisub.register_macro "#{script_name}/Cycle marker", "Cycle ED/TM/TS/... effect marker for selected lines", cycle_marker
aegisub.register_macro "#{script_name}/Add marker", "Copy marker from inline @'s into effect, or cycle if none present", copy_marker
