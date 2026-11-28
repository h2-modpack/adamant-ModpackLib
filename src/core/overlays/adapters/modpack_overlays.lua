local deps = ...

local logging = deps.logging
local system = deps.system

-- Overlay surface the Lib modpack runtime uses for its library-owned HUD lines and UI suppression.
return {
    order = deps.order,
    define = function(name, register)
        if type(name) ~= "string" or name == "" then
            logging.violate(
                "modpack.overlays.invalid_scope",
                "modpack.overlays.define: name must be a non-empty string"
            )
        end
        if type(register) ~= "function" then
            logging.violate(
                "overlays.invalid_registration",
                "modpack.overlays.define: register must be a function"
            )
        end

        local scopedOwnerId = "adamant-modpack." .. name
        return system.create(nil, scopedOwnerId).define(register)
    end,
    suppressForUi = deps.suppressForUi,
}
