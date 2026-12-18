--!strict
-- OmniWM script (managed by nix-macbook; edit here, not in ~/.config/omniwm).
-- Stage Manager-like focus: whichever window gains focus grows to full width.
-- With edge peek on (settings.luau, niri.edgePeekPercent), "full" leaves a
-- strip at each edge where the neighbouring windows peek in.
omniwm.on("window.active", function(e)
    -- Target the window by id: while focus is changing, "the focused
    -- window" may not be settled yet.
    if e.id then
        omniwm.dispatch("window", "set-container-primary-span", e.id, "100%")
    end
end)
