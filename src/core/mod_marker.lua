local deps = ...

local coordination = deps.coordination
local overlays = deps.overlays
local createSystem = deps.createSystem
local fallbackRegistry = deps.fallbackRegistry
local readHash = deps.readHash

-- The Lib's one mod marker: `Modded`, followed by the combined pack hash when one is shown.
-- The RunClear Modded stamp repeats this line in the same place.
local MARKER_OWNER = "adamant-lib.mod-marker"
local MARKER_TEXT = "Modded"
-- U+00B7 middle dot between the marker and the hash.
local HASH_SEPARATOR = " \194\183 "

local modMarker = {}
-- Import-local on purpose: a Lib re-import redefines the marker once, and the system
-- overlay define replaces the previous import's marker for the marker owner.
local markerDefined = false
-- Read fresh on every commit: a pack created before a Lib reload refreshes through its old
-- import, whose dispatch runs this live import's commit.
local hashText = ""

local function isRuntimeUncoordinated(activeRuntime)
    local packId = activeRuntime.module.getPackId()
    return not (packId and coordination.isRegistered(packId))
end

-- A standalone module (fallback UI without a coordinated pack) is running.
local function hasStandaloneModule()
    for _, activeRuntime in pairs(fallbackRegistry.runtimes or {}) do
        if isRuntimeUncoordinated(activeRuntime) then
            return true
        end
    end
    return false
end

local function isMarkerVisible()
    return hashText ~= "" or hasStandaloneModule()
end

local function markerText()
    if hashText == "" then
        return MARKER_TEXT
    end
    return MARKER_TEXT .. HASH_SEPARATOR .. hashText
end

--- Re-projects the marker, re-reading the combined pack hash.
function modMarker.refresh()
    overlays.dispatchCommit(MARKER_OWNER, {})
end

function modMarker.createMarker()
    if markerDefined then
        return
    end
    markerDefined = true
    local system = createSystem(MARKER_OWNER)
    system.overlays.define(function(overlay)
        overlay.createStamp("marker", {
            hudVisibility = "independent",
            componentName = "ModpackMark",
            region = "topRightStack",
            order = system.overlays.order.system,
            visible = isMarkerVisible,
            minWidth = 80,
        })
        overlay.onCommit(function(retained)
            hashText = readHash()
            retained.setLine("marker", markerText())
            retained.refresh("marker")
        end)
    end)
end

return modMarker
