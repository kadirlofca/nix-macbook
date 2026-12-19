--!strict
-- OmniWM script (managed by nix-macbook; edit here, not in ~/.config/omniwm).
-- Stage Manager-like: every window is a full-width column. With edge peeks on
-- (settings.luau, niri.edgePeekPercent = 10), OmniWM shrinks a full-width
-- column by 10% for each side that has a neighbour, so the neighbours peek in.
-- OmniWM doesn't always redraw a column at its saved width, so set it again
-- whenever a window gains focus.
omniwm.on("window.active", function(e)
    if e.id then
        omniwm.dispatch("window", "set-container-primary-span", e.id, "100%")
    end
end)
