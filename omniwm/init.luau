--!strict
-- OmniWM script (managed by nix-macbook; edit here, not in ~/.config/omniwm).

-- Stage Manager-like: every window is a full-width column. With edge peeks on
-- (settings.luau, niri.edgePeekPercent), OmniWM shrinks a full-width column by
-- the peek for each side that has a neighbour, so the neighbours peek in.
-- OmniWM doesn't always redraw a column at its saved width, so set it again
-- whenever a window gains focus.
omniwm.on("window.active", function(e)
    if e.id then
        omniwm.dispatch("window", "set-container-primary-span", e.id, "100%")
    end
end)

-- Where a new window's column goes in its workspace: Zen first, Ghostty
-- second, every other app at the end, so those stay in the order they opened.
-- Several windows of one app sit together, the newest last.
local order: { [string]: number } = {
    ["app.zen-browser.zen"] = 1,
    ["com.mitchellh.ghostty"] = 2,
}
local LAST = 3

local function rank(bundleId: string?): number
    return (bundleId and order[bundleId]) or LAST
end

omniwm.on("window.open", function(e)
    local r = rank(e.bundleId)
    if r == LAST then
        omniwm.dispatch("window", "move-column-to-last", e.id)
        return
    end
    -- Columns (in this window's workspace) that belong before it.
    local workspace: string? = nil
    for _, w in e.windows or {} do
        if w.id == e.id then workspace = w.workspace end
    end
    local before: { [number]: boolean } = {}
    local count = 0
    for _, w in e.windows or {} do
        if w.id ~= e.id and w.workspace == workspace and w.column
            and rank(w.bundleId) <= r and not before[w.column] then
            before[w.column] = true
            count += 1
        end
    end
    omniwm.dispatch("window", "move-column-to-index", e.id, count + 1)
end, { reads = { "windows" } })
