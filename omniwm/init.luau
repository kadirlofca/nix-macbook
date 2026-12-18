--!strict
-- OmniWM script (managed by nix-macbook; edit here, not in ~/.config/omniwm).
-- Stage Manager-like focus: whichever window gains focus grows to full width.
-- With edge peek on (settings.luau, niri.edgePeekPercent), "full" leaves a
-- strip at each edge where the neighbouring windows peek in.
omniwm.on("window.active", function(_e)
    omniwm.dispatch(omniwm.cmd.setContainerPrimarySpan("100%"))
end)
