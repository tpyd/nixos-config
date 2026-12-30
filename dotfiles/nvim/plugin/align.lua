-- :Align {Vim pattern} aligns the first match. :Align! aligns successive columns.
local api = vim.api

local function bounds(opts)
    local first, last = opts.line1, opts.line2
    if opts.range == 0 then
        local function matches(row)
            return vim.fn.match(vim.fn.getline(row), opts.args) >= 0
        end
        if not matches(first) then return end
        while first > 1 and matches(first - 1) do first = first - 1 end
        local count = api.nvim_buf_line_count(0)
        while last < count and matches(last + 1) do last = last + 1 end
    end
    return first, last
end

local function align(opts, ns)
    local first, last = bounds(opts)
    if not first then return 0 end
    local lines = api.nvim_buf_get_lines(0, first - 1, last, false)
    local rows, columns = {}, {}

    -- Record byte offsets before editing so inserted spaces never match again.
    for _, match in ipairs(vim.fn.matchstrlist(lines, opts.args)) do
        local i = match.idx + 1
        if match.text ~= "" and (opts.bang or not rows[i]) then
            local row = rows[i] or { offset = 0, width = 0, shift = 0 }
            rows[i] = row
            local field = lines[i]:sub(row.offset + 1, match.byteidx)
            local trimmed = field:gsub("[ \t]+$", "")
            local indent = row.offset == 0 and trimmed == ""
            if indent then trimmed = field end
            local cell = {
                start = row.offset + #trimmed,
                stop = match.byteidx,
                field = trimmed,
                gap = (indent or field == "" or match.text:find("^[ \t]")) and 0 or 1,
                text = match.text,
                row = row,
            }
            table.insert(row, cell)
            columns[#row] = columns[#row] or {}
            table.insert(columns[#row], cell)
            row.offset = match.byteidx + #match.text
        end
    end

    -- Tabs depend on where the previous column ended. Keep indentation intact.
    for _, column in ipairs(columns) do
        local target = 0
        for _, cell in ipairs(column) do
            local width = cell.row.width
            cell.width = width + vim.fn.strdisplaywidth(cell.field, width)
            target = math.max(target, cell.width + cell.gap)
        end
        for _, cell in ipairs(column) do
            local row = cell.row
            cell.pad = string.rep(" ", target - cell.width)
            row.width = target + vim.fn.strdisplaywidth(cell.text, target)
            row.shift = row.shift + #cell.pad - (cell.stop - cell.start)
            cell.col = cell.stop + row.shift
        end
    end

    for i, row in pairs(rows) do
        local y = first + i - 2
        -- Work backwards to keep byte offsets valid and preserve unrelated marks.
        for j = #row, 1, -1 do
            local cell = row[j]
            if lines[i]:sub(cell.start + 1, cell.stop) ~= cell.pad then
                api.nvim_buf_set_text(0, y, cell.start, y, cell.stop, { cell.pad })
            end
        end
        if ns then
            for _, cell in ipairs(row) do
                api.nvim_buf_set_extmark(0, ns, y, cell.col, {
                    end_col = cell.col + #cell.text, hl_group = "Substitute",
                })
            end
        end
    end
    return 1
end

api.nvim_create_user_command("Align", function(opts)
    if opts.args == "" then
        -- Reopen the command line so the prompt also gets incremental preview.
        local range = opts.range > 0 and ("%d,%d"):format(opts.line1, opts.line2) or ""
        api.nvim_feedkeys(":" .. range .. "Align" .. (opts.bang and "! " or " "), "n", false)
        return
    end
    align(opts)
end, {
    range = true,
    bang = true,
    nargs = "?",
    desc = "Align the first or all (!) matches of a Vim pattern",
    preview = function(opts, ns)
        if opts.args == "" then return 0 end
        -- Incomplete patterns are normal while typing.
        local ok, result = pcall(align, opts, ns)
        return ok and result or 0
    end,
})
