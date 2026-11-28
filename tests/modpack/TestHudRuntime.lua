local lu = require('luaunit')
local createOverlayHarness = require("tests/harness/create_overlay_harness")

TestHudRuntime = {}

local ORDER = { system = 0, modpack = 100, module = 1000, debug = 2000 }

-- Records the combined marker's declarations and the last text it projected.
local function createRecordingSurface()
    local surface = { order = ORDER, defines = 0, specs = {}, lines = {} }
    surface.define = function(name, register)
        surface.defines = surface.defines + 1
        surface.name = name
        local commit
        register({
            createStamp = function(lineName, spec)
                spec.isStamp = true
                surface.specs[lineName] = spec
            end,
            createLine = function(lineName, spec)
                surface.specs[lineName] = spec
            end,
            onCommit = function(callback)
                commit = callback
            end,
        })
        commit({
            setLine = function(lineName, value)
                surface.lines[lineName] = value
            end,
            refreshOwned = function() end,
        })
        return true
    end
    return surface
end

local function createSetup(surface)
    local registry = { packs = {}, packList = {} }
    local marker = ModpackTestApi.createCombinedMarker(surface or createRecordingSurface(), registry)
    return registry, marker
end

-- Adds a pack whose canonical hash is `state.canonical`, as createPack registers it.
local function addPack(registry, marker, packId, state, hideHashMarker)
    local config = { ModEnabled = state.enabled ~= false }
    local configHash = {
        GetConfigHash = function()
            return state.canonical, ModpackTestApi.fingerprint(state.canonical)
        end,
        ApplyConfigHash = function() return true end,
    }
    local hud = ModpackTestApi.createHud(packId, configHash, config, hideHashMarker, marker)
    registry.packList[#registry.packList + 1] = packId
    registry.packs[packId] = { hud = hud }
    hud.setModMarker(config.ModEnabled)
    return hud, config
end

local function combined(...)
    return ModpackTestApi.fingerprint(table.concat({ ... }, "||"))
end

function TestHudRuntime:testSinglePackShowsItsOwnFingerprint()
    local surface = createRecordingSurface()
    local registry, marker = createSetup(surface)
    addPack(registry, marker, "alpha", { canonical = "_v=3|A=1" })

    lu.assertEquals(surface.defines, 1)
    lu.assertEquals(surface.name, "hash")
    lu.assertEquals(surface.lines.hash, ModpackTestApi.fingerprint("_v=3|A=1"))
    lu.assertEquals(surface.lines.victoryHash, surface.lines.hash)
    lu.assertTrue(surface.specs.hash.visible())
end

function TestHudRuntime:testMarkerSitsUnderModdedInPlayAndOnVictory()
    local surface = createRecordingSurface()
    local registry, marker = createSetup(surface)
    addPack(registry, marker, "alpha", { canonical = "_v=3" })

    local stamp = surface.specs.hash
    lu.assertTrue(stamp.isStamp)
    lu.assertEquals(stamp.region, "topRightStack")
    lu.assertEquals(stamp.hudVisibility, "independent")
    lu.assertEquals(stamp.order, ORDER.system + 1)
    lu.assertEquals(surface.specs.victoryHash.region, "victoryStack")
    lu.assertNil(surface.specs.victoryHash.isStamp)
end

function TestHudRuntime:testSeveralPacksCombineIndependentOfRegistrationOrder()
    local first = createRecordingSurface()
    local registryA, markerA = createSetup(first)
    addPack(registryA, markerA, "alpha", { canonical = "_v=3|A=1" })
    addPack(registryA, markerA, "beta", { canonical = "_v=3|B=2" })

    local second = createRecordingSurface()
    local registryB, markerB = createSetup(second)
    addPack(registryB, markerB, "beta", { canonical = "_v=3|B=2" })
    addPack(registryB, markerB, "alpha", { canonical = "_v=3|A=1" })

    lu.assertEquals(first.lines.hash, second.lines.hash)
    lu.assertEquals(first.lines.hash, combined("alpha=_v=3|A=1", "beta=_v=3|B=2"))
    lu.assertEquals(first.defines, 1)
end

function TestHudRuntime:testConfigChangeInOnePackChangesMarkerOnFlush()
    local surface = createRecordingSurface()
    local registry, marker = createSetup(surface)
    local alphaState = { canonical = "_v=3|A=1" }
    local alpha = addPack(registry, marker, "alpha", alphaState)
    addPack(registry, marker, "beta", { canonical = "_v=3|B=2" })
    local before = surface.lines.hash

    alphaState.canonical = "_v=3|A=5"
    alpha.markHashDirty()
    lu.assertEquals(surface.lines.hash, before)

    alpha.flushPendingHash()
    lu.assertEquals(surface.lines.hash, combined("alpha=_v=3|A=5", "beta=_v=3|B=2"))
end

function TestHudRuntime:testDisabledPackDoesNotContribute()
    local surface = createRecordingSurface()
    local registry, marker = createSetup(surface)
    addPack(registry, marker, "alpha", { canonical = "_v=3|A=1" })
    local beta, betaConfig = addPack(registry, marker, "beta", { canonical = "_v=3|B=2", enabled = false })
    lu.assertEquals(surface.lines.hash, ModpackTestApi.fingerprint("_v=3|A=1"))

    betaConfig.ModEnabled = true
    beta.setModMarker(true)
    lu.assertEquals(surface.lines.hash, combined("alpha=_v=3|A=1", "beta=_v=3|B=2"))

    betaConfig.ModEnabled = false
    beta.setModMarker(false)
    lu.assertEquals(surface.lines.hash, ModpackTestApi.fingerprint("_v=3|A=1"))
end

function TestHudRuntime:testNoEnabledPackLeavesMarkerEmptyAndHidden()
    local surface = createRecordingSurface()
    local registry, marker = createSetup(surface)
    addPack(registry, marker, "alpha", { canonical = "_v=3", enabled = false })

    lu.assertEquals(surface.lines.hash, "")
    lu.assertFalse(surface.specs.hash.visible())
end

function TestHudRuntime:testHideHashMarkerHidesOnlyWhenEveryContributorHides()
    local surface = createRecordingSurface()
    local registry, marker = createSetup(surface)
    addPack(registry, marker, "alpha", { canonical = "_v=3|A=1" }, true)
    lu.assertFalse(surface.specs.hash.visible())

    addPack(registry, marker, "beta", { canonical = "_v=3|B=2" }, false)
    lu.assertTrue(surface.specs.hash.visible())
    -- A hiding pack still contributes to the fingerprint.
    lu.assertEquals(surface.lines.hash, combined("alpha=_v=3|A=1", "beta=_v=3|B=2"))
end

function TestHudRuntime:testMarkerQualifiesTheVictoryStampAndShowsUnderIt()
    local h = createOverlayHarness()
    local alpha, hooks = {}, {}
    h.game.setAlpha = function(args) alpha[args.Id] = args.Fraction end
    h.modutil.Path.Wrap = function(path, handler) hooks[path] = handler end
    local surface = {
        order = ORDER,
        define = function(name, register)
            return h.createSystem("adamant-modpack." .. name).overlays.define(register)
        end,
    }
    local registry, marker = createSetup(surface)
    local hud, config = addPack(registry, marker, "alpha", { canonical = "_v=3" })

    local function component(name)
        local found = h.game.hudScreen.Components["AdamantOverlay_" .. name .. "_text"]
        lu.assertNotNil(found, name)
        return found
    end
    local function data(name)
        return h.game.screenData.HUD.ComponentData["AdamantOverlay_" .. name .. "_text"]
    end
    local function setRunClear(open)
        hooks[open and "OnScreenOpened" or "OnScreenCloseFinished"](function(screen)
            h.game.activeScreens[screen.Name] = open and screen or nil
        end, { Name = "RunClear" })
    end
    local function victoryStamp()
        return h.game.hudScreen.Components.AdamantVictoryStamp
    end

    h.game.showingCombatUI = false
    marker.refresh()
    lu.assertEquals(alpha[component("ModpackMark_Hash").Id], 1)

    setRunClear(true)
    lu.assertNotNil(victoryStamp())
    lu.assertEquals(alpha[component("ModpackMark_Hash").Id], 0)
    lu.assertEquals(alpha[component("ModpackMark_VictoryHash").Id], 1)
    lu.assertEquals(data("ModpackMark_VictoryHash").Y, 48)
    setRunClear(false)

    config.ModEnabled = false
    hud.setModMarker(false)
    setRunClear(true)
    lu.assertNil(victoryStamp())
    setRunClear(false)
end
