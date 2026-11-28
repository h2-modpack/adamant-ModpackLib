local lu = require('luaunit')
local createOverlayHarness = require("tests/harness/create_overlay_harness")

TestHudRuntime = {}

local SEPARATOR = " \194\183 "

local function fingerprint(canonical)
    return ModpackTestApi.fingerprint(canonical)
end

local function combined(...)
    return fingerprint(table.concat({ ... }, "||"))
end

-- Adds a pack whose canonical hash is `state.canonical`, as createPack registers it.
local function addPack(registry, marker, packId, state, hideHashMarker)
    local config = { ModEnabled = state.enabled ~= false }
    local configHash = {
        GetConfigHash = function()
            return state.canonical, fingerprint(state.canonical)
        end,
        ApplyConfigHash = function() return true end,
    }
    local hud = ModpackTestApi.createHud(packId, configHash, config, hideHashMarker, marker)
    registry.packList[#registry.packList + 1] = packId
    registry.packs[packId] = { hud = hud }
    hud.setModMarker(config.ModEnabled)
    return hud, config
end

local function createPackSetup()
    local registry = { packs = {}, packList = {} }
    local marker = { refreshes = 0 }
    marker.refresh = function()
        marker.refreshes = marker.refreshes + 1
    end
    return registry, marker
end

function TestHudRuntime:testSinglePackShowsItsOwnFingerprint()
    local registry, marker = createPackSetup()
    addPack(registry, marker, "alpha", { canonical = "_v=3|A=1" })

    lu.assertEquals(ModpackTestApi.readCombinedHash(registry), fingerprint("_v=3|A=1"))
    lu.assertEquals(marker.refreshes, 1)
end

function TestHudRuntime:testSeveralPacksCombineIndependentOfRegistrationOrder()
    local registryA, markerA = createPackSetup()
    addPack(registryA, markerA, "alpha", { canonical = "_v=3|A=1" })
    addPack(registryA, markerA, "beta", { canonical = "_v=3|B=2" })

    local registryB, markerB = createPackSetup()
    addPack(registryB, markerB, "beta", { canonical = "_v=3|B=2" })
    addPack(registryB, markerB, "alpha", { canonical = "_v=3|A=1" })

    lu.assertEquals(ModpackTestApi.readCombinedHash(registryA), ModpackTestApi.readCombinedHash(registryB))
    lu.assertEquals(ModpackTestApi.readCombinedHash(registryA), combined("alpha=_v=3|A=1", "beta=_v=3|B=2"))
end

function TestHudRuntime:testConfigChangeInOnePackChangesHashOnFlush()
    local registry, marker = createPackSetup()
    local alphaState = { canonical = "_v=3|A=1" }
    local alpha = addPack(registry, marker, "alpha", alphaState)
    addPack(registry, marker, "beta", { canonical = "_v=3|B=2" })
    local before = ModpackTestApi.readCombinedHash(registry)

    alphaState.canonical = "_v=3|A=5"
    alpha.markHashDirty()
    lu.assertEquals(ModpackTestApi.readCombinedHash(registry), before)
    lu.assertEquals(marker.refreshes, 2)

    alpha.flushPendingHash()
    lu.assertEquals(marker.refreshes, 3)
    lu.assertEquals(ModpackTestApi.readCombinedHash(registry), combined("alpha=_v=3|A=5", "beta=_v=3|B=2"))
end

function TestHudRuntime:testDisabledPackDoesNotContribute()
    local registry, marker = createPackSetup()
    addPack(registry, marker, "alpha", { canonical = "_v=3|A=1" })
    local beta, betaConfig = addPack(registry, marker, "beta", { canonical = "_v=3|B=2", enabled = false })
    lu.assertEquals(ModpackTestApi.readCombinedHash(registry), fingerprint("_v=3|A=1"))

    betaConfig.ModEnabled = true
    beta.setModMarker(true)
    lu.assertEquals(ModpackTestApi.readCombinedHash(registry), combined("alpha=_v=3|A=1", "beta=_v=3|B=2"))

    betaConfig.ModEnabled = false
    beta.setModMarker(false)
    lu.assertEquals(ModpackTestApi.readCombinedHash(registry), fingerprint("_v=3|A=1"))
end

function TestHudRuntime:testHashShowsUnlessEveryContributorHidesIt()
    local registry, marker = createPackSetup()
    addPack(registry, marker, "alpha", { canonical = "_v=3|A=1" }, true)
    lu.assertEquals(ModpackTestApi.readCombinedHash(registry), "")

    addPack(registry, marker, "beta", { canonical = "_v=3|B=2" }, false)
    -- A hiding pack still contributes to the fingerprint.
    lu.assertEquals(ModpackTestApi.readCombinedHash(registry), combined("alpha=_v=3|A=1", "beta=_v=3|B=2"))
end

-- The Lib mod marker over the real overlay renderer.
TestModMarker = {}

function TestModMarker:setUp()
    local h = createOverlayHarness()
    self.h = h
    self.marker = h.harness.modMarker
    self.packs = h.harness.registry.modpacks
    self.runtimes = h.harness.registry.fallback.runtimes
    self.texts, self.alpha, self.hooks = {}, {}, {}
    h.game.setAlpha = function(args) self.alpha[args.Id] = args.Fraction end
    h.game.modifyTextBox = function(args) self.texts[args.Id] = args.Text end
    h.modutil.Path.Wrap = function(path, handler) self.hooks[path] = handler end
    h.game.showingCombatUI = false
    self.marker.createMarker()
end

function TestModMarker:tearDown()
    for key in pairs(self.runtimes) do
        self.runtimes[key] = nil
    end
    for key in pairs(self.packs.packs) do
        self.packs.packs[key] = nil
    end
    for index = #self.packs.packList, 1, -1 do
        self.packs.packList[index] = nil
    end
end

function TestModMarker:addStandaloneModule()
    self.runtimes.standalone = { module = { getPackId = function() return nil end } }
    self.marker.refresh()
end

function TestModMarker:component()
    return self.h.game.hudScreen.Components.AdamantOverlay_ModpackMark_text
end

function TestModMarker:shown()
    local component = self:component()
    if component == nil or self.alpha[component.Id] ~= 1 then
        return nil
    end
    return self.texts[component.Id]
end

function TestModMarker:setRunClear(open)
    self.hooks[open and "OnScreenOpened" or "OnScreenCloseFinished"](function(screen)
        self.h.game.activeScreens[screen.Name] = open and screen or nil
    end, { Name = "RunClear" })
end

function TestModMarker:victoryText()
    local victory = self.h.game.hudScreen.Components.AdamantVictoryStamp
    return victory and self.texts[victory.Id] or nil
end

function TestModMarker:testNothingShownWithoutModulesOrPacks()
    self.marker.refresh()
    lu.assertNil(self:shown())
    self:setRunClear(true)
    lu.assertNil(self:victoryText())
end

function TestModMarker:testStandaloneModuleShowsModdedOnly()
    self:addStandaloneModule()
    lu.assertEquals(self:shown(), "Modded")
    local data = self.h.game.screenData.HUD.ComponentData.AdamantOverlay_ModpackMark_text
    lu.assertEquals(data.Y, 10)
end

function TestModMarker:testPackShowsModdedWithItsHash()
    addPack(self.packs, self.marker, "alpha", { canonical = "_v=3|A=1" })
    lu.assertEquals(self:shown(), "Modded" .. SEPARATOR .. fingerprint("_v=3|A=1"))
end

function TestModMarker:testStandaloneModuleAndPackShareOneLine()
    self:addStandaloneModule()
    addPack(self.packs, self.marker, "alpha", { canonical = "_v=3|A=1" })
    lu.assertEquals(self:shown(), "Modded" .. SEPARATOR .. fingerprint("_v=3|A=1"))
end

function TestModMarker:testPackHiddenByEveryPackShowsNothingAlone()
    addPack(self.packs, self.marker, "alpha", { canonical = "_v=3|A=1" }, true)
    lu.assertNil(self:shown())
    self:setRunClear(true)
    lu.assertNil(self:victoryText())
    self:setRunClear(false)

    self:addStandaloneModule()
    lu.assertEquals(self:shown(), "Modded")
end

function TestModMarker:testVictoryLabelRepeatsTheLineInPlace()
    local hud, config = addPack(self.packs, self.marker, "alpha", { canonical = "_v=3|A=1" })
    local line = self:shown()

    self:setRunClear(true)
    lu.assertEquals(self:victoryText(), line)
    lu.assertEquals(self.alpha[self:component().Id], 0)
    local stampLayout = self.h.game.screenData.HUD.ComponentData.AdamantVictoryStamp
    local lineLayout = self.h.game.screenData.HUD.ComponentData.AdamantOverlay_ModpackMark_text
    lu.assertEquals(stampLayout.Y, lineLayout.Y)
    lu.assertEquals(stampLayout.RightOffset, lineLayout.RightOffset)
    self:setRunClear(false)

    config.ModEnabled = false
    hud.setModMarker(false)
    self:setRunClear(true)
    lu.assertNil(self:victoryText())
end

function TestModMarker:testModuleLineNeverBecomesTheVictoryLabel()
    local host, author = self.h.createModuleWithOverlays("test.marker.module", function(overlays)
        lu.assertNil(overlays.createStamp)
        overlays.createLine("status", { componentName = "MarkerModuleStatus", region = "topRightStack",
            hudVisibility = "independent", columns = { { key = "text" } } })
        overlays.onCommit(function(_, _, ctx)
            ctx.setLine("status", { text = "Quick Pause on" })
            ctx.refreshOwned()
        end)
    end)
    lu.assertTrue(author.activate())
    self.h.overlays.dispatchCommit(host, {})

    addPack(self.packs, self.marker, "alpha", { canonical = "_v=3|A=1" }, true)
    self:setRunClear(true)
    lu.assertNil(self:victoryText())
    self:setRunClear(false)

    addPack(self.packs, self.marker, "beta", { canonical = "_v=3|B=2" })
    local line = self:shown()
    lu.assertEquals(line, "Modded" .. SEPARATOR .. combined("alpha=_v=3|A=1", "beta=_v=3|B=2"))
    self:setRunClear(true)
    lu.assertEquals(self:victoryText(), line)
end

function TestModMarker:testPackFromBeforeALibReloadUpdatesTheLiveMarker()
    local staleMarker = self.marker
    addPack(self.packs, staleMarker, "alpha", { canonical = "_v=3|A=1" })
    local base = self.h.harness
    local liveMarker = base.import('core/mod_marker.lua', nil, {
        coordination = base.coordinator,
        overlays = base.overlays,
        createSystem = base.createSystem,
        fallbackRegistry = base.registry.fallback,
        readHash = function()
            return ModpackTestApi.readCombinedHash(base.registry.modpacks)
        end,
    })
    liveMarker.createMarker()
    lu.assertEquals(self:shown(), "Modded" .. SEPARATOR .. fingerprint("_v=3|A=1"))

    self.packs.packs.alpha = nil
    self.packs.packList[1] = nil
    local state = { canonical = "_v=3|A=7" }
    local hud = addPack(self.packs, staleMarker, "alpha", state)
    lu.assertEquals(self:shown(), "Modded" .. SEPARATOR .. fingerprint("_v=3|A=7"))

    state.canonical = "_v=3|A=9"
    hud.updateHash()
    lu.assertEquals(self:shown(), "Modded" .. SEPARATOR .. fingerprint("_v=3|A=9"))
end
