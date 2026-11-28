local deps = ...
local rom = deps.rom
local storage = deps.storage
local coordination = deps.coordination
local overlaySurface = deps.overlaySurface
local getLiveModule = deps.getLiveModule
local hotkeys = deps.hotkeys
local packRegistry = import("core/modpack/registry.lua", nil, {
    modpackRegistry = deps.packRegistry,
})

local logging = import "core/modpack/logging.lua"
local hashCodec = import "core/modpack/hash/codec.lua"
local createModuleRegistry = import("core/modpack/modules/registry.lua", nil, {
    rom = rom,
    logging = logging,
})
local profileTools = import("core/modpack/profiles/audit.lua", nil, {
    hashCodec = hashCodec,
    logging = logging,
})
local fingerprint = import "core/modpack/hash/fingerprint.lua"
local createConfigHash = import("core/modpack/hash/config_hash.lua", nil, {
    rom = rom,
    hashCodec = hashCodec,
    logging = logging,
    fingerprint = fingerprint,
})
local createHud = import("core/modpack/hud/runtime.lua")
local createCombinedMarker = import("core/modpack/hud/combined_marker.lua", nil, {
    overlaySurface = overlaySurface,
    packRegistry = packRegistry,
    hashCodec = hashCodec,
    fingerprint = fingerprint,
    createTheme = deps.createTheme,
})
local createUI = import("core/modpack/ui/window.lua", nil, {
    rom = rom,
    logging = logging,
    uiSession = deps.uiSession,
    setupRunData = deps.setupRunData,
    createModuleFrame = deps.createModuleFrame,
    hotkeyOverview = deps.hotkeyOverview,
    openLibWindow = deps.openLibWindow,
})

local constructors = {
    createModuleRegistry = createModuleRegistry,
    createConfigHash = createConfigHash,
    createHud = createHud,
    createUI = createUI,
    createTheme = deps.createTheme,
}

return import("core/modpack/pack_bootstrap.lua", nil, {
    rom = rom,
    uiSession = deps.uiSession,
    logging = logging,
    storage = storage,
    coordination = coordination,
    overlaySurface = overlaySurface,
    getLiveModule = getLiveModule,
    profileTools = profileTools,
    constructors = constructors,
    packRegistry = packRegistry,
    combinedMarker = createCombinedMarker(),
    hotkeys = hotkeys,
})
