local lu = require("luaunit")
local createOverlayHarness = require("tests/harness/create_overlay_harness")

TestOverlays_Retained = {}

function TestOverlays_Retained:setUp()
    self.h = createOverlayHarness()
end

function TestOverlays_Retained:tearDown()
    if self.restoreWarnings then
        self.restoreWarnings()
        self.restoreWarnings = nil
    end
end

function TestOverlays_Retained:captureWarnings()
    local warnings = {}
    local previousPrint = self.h.harness.env.print
    self.h.config.DebugMode = true
    self.h.harness.env.print = function(msg)
        warnings[#warnings + 1] = msg
    end
    self.restoreWarnings = function()
        self.h.config.DebugMode = false
        self.h.harness.env.print = previousPrint
    end
    return warnings
end

function TestOverlays_Retained:createModuleWithOverlays(pluginGuid, declareOverlays, opts)
    return self.h.createModuleWithOverlays(pluginGuid, declareOverlays, opts)
end

function TestOverlays_Retained:testIndependentLinesAndTablesRespectOwnVisibilityAndSuppression()
    local alpha, visible = {}, true
    self.h.game.setAlpha = function(args) alpha[args.Id] = args.Fraction end
    local host, author = self:createModuleWithOverlays("test.independent", function(overlays)
        overlays.createLine("ordinary", { componentName = "Ordinary", columns = { { key = "text" } } })
        overlays.createLine("persistent", { componentName = "Persistent", hudVisibility = "independent",
            visible = function() return visible end, columns = { { key = "text" } } })
        overlays.createTable("table", { componentName = "PersistentTable", hudVisibility = "independent",
            maxRows = 1, columns = { { key = "text" } } })
        overlays.onCommit(function(_, _, overlay)
            overlay.setLine("ordinary", { text = "ordinary" })
            overlay.setLine("persistent", { text = "persistent" })
            overlay.setTable("table", { { text = "row" } })
            overlay.refreshOwned()
        end)
    end)
    local ok, err = author.activate()
    lu.assertTrue(ok, tostring(err))
    local function opacity(name)
        return alpha[self.h.game.hudScreen.Components["AdamantOverlay_" .. name .. "_text"].Id]
    end
    local y = self.h.game.screenData.HUD.ComponentData.AdamantOverlay_Persistent_text.Y
    self.h.game.showingCombatUI = false
    self.h.overlays.dispatchCommit(host, {})
    lu.assertEquals(opacity("Ordinary"), 0)
    lu.assertEquals(opacity("Persistent"), 1)
    lu.assertEquals(opacity("PersistentTable_1"), 1)
    lu.assertEquals(self.h.game.screenData.HUD.ComponentData.AdamantOverlay_Persistent_text.Y, y)
    local token = self.h.overlays.suppressForUi()
    lu.assertEquals(opacity("Persistent"), 0)
    lu.assertEquals(opacity("PersistentTable_1"), 0)
    token.release()
    lu.assertEquals(opacity("Persistent"), 1)
    visible = false
    self.h.overlays.dispatchCommit(host, {})
    lu.assertEquals(opacity("Persistent"), 0)
    self.h.game.hudScreen = { Components = {} }
    self.h.overlays.dispatchCommit(host, {})
    lu.assertEquals(opacity("PersistentTable_1"), 1)
    self.h.game.showingCombatUI = true
    self.h.overlays.dispatchCommit(host, {})
    lu.assertEquals(opacity("Ordinary"), 1)
    lu.assertEquals(opacity("Persistent"), 0)
end

function TestOverlays_Retained:testVictoryUsesOneDedicatedStampAndRestoresRegularOverlays()
    local alpha, texts, hooks = {}, {}, {}
    local stampVisible = true
    self.h.game.setAlpha = function(args) alpha[args.Id] = args.Fraction end
    self.h.game.modifyTextBox = function(args) texts[args.Id] = args.Text end
    self.h.game.insertGroupInFront = function(args)
        lu.assertEquals(args, {
            Name = "AdamantVictoryStamp", DestinationName = "Combat_Menu_TraitTray_Overlay_Additive",
        })
    end
    self.h.modutil.Path.Wrap = function(path, handler) hooks[path] = handler end
    self.h.createSystem("test.victory.stamp").overlays.define(function(overlays)
        overlays.createStamp("stamp", {
            componentName = "VictoryStamp", hudVisibility = "independent", order = 0,
            visible = function() return stampVisible end,
        })
        overlays.createStamp("hash", {
            componentName = "VictoryHash", hudVisibility = "independent", order = 1,
            visible = function() return stampVisible end,
        })
        overlays.createLine("otherSystem", { componentName = "OtherSystem", hudVisibility = "independent" })
        overlays.onCommit(function(ctx)
            ctx.setLine("stamp", "Modded")
            ctx.setLine("hash", "abcd1234")
            ctx.setLine("otherSystem", "Other system")
            ctx.refreshOwned()
        end)
    end)
    local host, author = self:createModuleWithOverlays("test.victory.module", function(overlays)
        lu.assertNil(overlays.createStamp)
        overlays.createLine("ordinary", { componentName = "VictoryOrdinary", columns = { { key = "text" } } })
        overlays.createLine("persistent", { componentName = "VictoryPersistent", hudVisibility = "independent",
            columns = { { key = "text" } } })
        overlays.createTable("table", { componentName = "VictoryTable", hudVisibility = "independent",
            maxRows = 1, columns = { { key = "text" } } })
        overlays.onCommit(function(_, _, ctx)
            ctx.setLine("ordinary", { text = "Ordinary" })
            ctx.setLine("persistent", { text = "Persistent" })
            ctx.setTable("table", { { text = "Table" } })
            ctx.refreshOwned()
        end)
    end)
    lu.assertTrue(author.activate())
    self.h.overlays.dispatchCommit(host, {})
    local function id(name)
        local component = self.h.game.hudScreen.Components["AdamantOverlay_" .. name .. "_text"]
        lu.assertNotNil(component, name)
        return component.Id
    end
    local function open(name)
        hooks.OnScreenOpened(function(screen) self.h.game.activeScreens[screen.Name] = screen end, { Name = name })
    end
    local function close(name)
        hooks.OnScreenCloseFinished(function(screen) self.h.game.activeScreens[screen.Name] = nil end, { Name = name })
    end
    local function victory()
        return self.h.game.hudScreen.Components.AdamantVictoryStamp
    end
    lu.assertNil(victory())
    open("RunClear")
    local originalStamp = id("VictoryStamp")
    lu.assertEquals(alpha[originalStamp], 0)
    lu.assertEquals(alpha[id("VictoryHash")], 0)
    lu.assertEquals(texts[victory().Id], "Modded")
    lu.assertEquals(alpha[victory().Id], 1)
    local layout = self.h.game.screenData.HUD.ComponentData.AdamantVictoryStamp
    lu.assertEquals(layout.GroupName, "AdamantVictoryStamp")
    lu.assertEquals(layout.RightOffset, 24)
    lu.assertEquals(layout.Y, 16)
    local firstVictory = victory().Id
    for _, name in ipairs({ "VictoryOrdinary", "VictoryPersistent", "VictoryTable_1", "OtherSystem" }) do
        lu.assertEquals(alpha[id(name)], 0)
    end
    open("TraitTrayScreen")
    close("TraitTrayScreen")
    self.h.overlays.dispatchCommit(host, {})
    lu.assertEquals(victory().Id, firstVictory)
    lu.assertEquals(alpha[id("VictoryPersistent")], 0)
    local token = self.h.overlays.suppressForUi()
    lu.assertNil(victory())
    token.release()
    lu.assertEquals(alpha[victory().Id], 1)
    stampVisible = false
    self.h.overlays.dispatchCommit("test.victory.stamp", {})
    lu.assertNil(victory())
    stampVisible = true
    self.h.game.hudScreen = { Components = {} }
    self.h.overlays.dispatchCommit("test.victory.stamp", {})
    lu.assertNotEquals(id("VictoryStamp"), originalStamp)
    lu.assertEquals(texts[victory().Id], "Modded")
    lu.assertEquals(alpha[id("VictoryStamp")], 0)
    self.h.game.showingCombatUI = false
    close("RunClear")
    lu.assertNil(victory())
    lu.assertNil(self.h.game.screenData.HUD.ComponentData.AdamantVictoryStamp)
    lu.assertEquals(alpha[id("VictoryStamp")], 1)
    lu.assertEquals(alpha[id("VictoryOrdinary")], 0)
    lu.assertEquals(alpha[id("VictoryPersistent")], 1)
    lu.assertEquals(alpha[id("OtherSystem")], 1)
    open("RunClear")
    lu.assertEquals(texts[victory().Id], "Modded")
    lu.assertEquals(alpha[id("VictoryPersistent")], 0)
    close("RunClear")
    lu.assertNil(victory())
end

function TestOverlays_Retained:testVictoryStackRowsFollowStampEligibility()
    local alpha, hooks = {}, {}
    local inserts = 0
    local stampVisible = true
    self.h.game.setAlpha = function(args) alpha[args.Id] = args.Fraction end
    self.h.game.insertGroupInFront = function(args)
        inserts = inserts + 1
        lu.assertEquals(args, {
            Name = "AdamantVictoryStamp", DestinationName = "Combat_Menu_TraitTray_Overlay_Additive",
        })
    end
    self.h.modutil.Path.Wrap = function(path, handler) hooks[path] = handler end
    self.h.createSystem("test.victory.stack.stamp").overlays.define(function(overlays)
        overlays.createStamp("stamp", {
            componentName = "StackStamp", hudVisibility = "independent",
            visible = function() return stampVisible end,
        })
        overlays.onCommit(function(ctx)
            ctx.setLine("stamp", "Modded")
            ctx.refreshOwned()
        end)
    end)
    local host, author = self:createModuleWithOverlays("test.victory.stack.module", function(overlays)
        lu.assertNil(overlays.createStamp)
        overlays.createLine("regular", { componentName = "StackRegular", hudVisibility = "independent",
            columns = { { key = "text" } } })
        overlays.createLine("summary", { region = "victoryStack", componentName = "StackSummary",
            columns = { { key = "text" } } })
        overlays.createTable("rows", { region = "victoryStack", componentName = "StackRows",
            order = overlays.order.module + 1, maxRows = 2, columns = { { key = "text" } } })
        overlays.onCommit(function(_, _, ctx)
            ctx.setLine("regular", { text = "Regular" })
            ctx.setLine("summary", { text = "Summary" })
            ctx.setTable("rows", { { text = "Row 1" }, { text = "Row 2" } })
            ctx.refreshOwned()
        end)
    end)
    lu.assertTrue(author.activate())
    self.h.overlays.dispatchCommit(host, {})
    local function id(name)
        local component = self.h.game.hudScreen.Components["AdamantOverlay_" .. name .. "_text"]
        lu.assertNotNil(component, name)
        return component.Id
    end
    local function open(name)
        hooks.OnScreenOpened(function(screen) self.h.game.activeScreens[screen.Name] = screen end, { Name = name })
    end
    local function close(name)
        hooks.OnScreenCloseFinished(function(screen) self.h.game.activeScreens[screen.Name] = nil end, { Name = name })
    end
    local function victory()
        return self.h.game.hudScreen.Components.AdamantVictoryStamp
    end
    local stackNames = { "StackSummary", "StackRows_1", "StackRows_2" }
    local function assertStackAlpha(expected)
        for _, name in ipairs(stackNames) do
            lu.assertEquals(alpha[id(name)], expected, name)
        end
    end
    assertStackAlpha(0)
    lu.assertEquals(alpha[id("StackRegular")], 1)
    lu.assertTrue(inserts >= 3)
    local insertsBeforeOpen = inserts
    open("RunClear")
    lu.assertEquals(alpha[victory().Id], 1)
    lu.assertEquals(inserts, insertsBeforeOpen + 1)
    assertStackAlpha(1)
    lu.assertEquals(alpha[id("StackRegular")], 0)
    local componentData = self.h.game.screenData.HUD.ComponentData
    local stampLayout = componentData.AdamantVictoryStamp
    lu.assertEquals(stampLayout.Y, 16)
    local expectedY = { 16 + 28 + 4, 16 + 28 + 4 + 32, 16 + 28 + 4 + 64 }
    for index, name in ipairs(stackNames) do
        local layout = componentData["AdamantOverlay_" .. name .. "_text"]
        lu.assertEquals(layout.GroupName, "AdamantVictoryStamp", name)
        lu.assertEquals(layout.RightOffset, 24, name)
        lu.assertEquals(layout.TextArgs.FontSize, stampLayout.TextArgs.FontSize, name)
        lu.assertEquals(layout.Y, expectedY[index], name)
    end
    self.h.game.showingCombatUI = false
    hooks.HideCombatUI(function() end, true, {})
    assertStackAlpha(1)
    lu.assertEquals(alpha[id("StackRegular")], 0)
    self.h.game.showingCombatUI = true
    local insertsBeforeSuppress = inserts
    local token = self.h.overlays.suppressForUi()
    lu.assertNil(victory())
    assertStackAlpha(0)
    token.release()
    lu.assertEquals(alpha[victory().Id], 1)
    assertStackAlpha(1)
    lu.assertEquals(inserts, insertsBeforeSuppress + 1)
    stampVisible = false
    self.h.overlays.dispatchCommit("test.victory.stack.stamp", {})
    lu.assertNil(victory())
    assertStackAlpha(0)
    stampVisible = true
    self.h.overlays.dispatchCommit("test.victory.stack.stamp", {})
    lu.assertEquals(alpha[victory().Id], 1)
    assertStackAlpha(1)
    local insertsBeforeRebuild = inserts
    self.h.game.hudScreen = { Components = {} }
    self.h.overlays.dispatchCommit(host, {})
    lu.assertEquals(alpha[victory().Id], 1)
    assertStackAlpha(1)
    lu.assertEquals(inserts, insertsBeforeRebuild + 4)
    lu.assertEquals(componentData.AdamantOverlay_StackSummary_text.GroupName, "AdamantVictoryStamp")
    close("RunClear")
    lu.assertNil(victory())
    assertStackAlpha(0)
    lu.assertEquals(alpha[id("StackRegular")], 1)
end

function TestOverlays_Retained:testRejectsUnknownHudVisibilityPolicy()
    lu.assertError(function()
        self:createModuleWithOverlays("test.independent.invalid", function(overlays)
            overlays.createLine("line", { hudVisibility = "always" })
        end)
    end)
end

function TestOverlays_Retained:testSystemOverlayLineProjectsThroughCommitContext()
    local modified = {}
    self.h.game.modifyTextBox = function(args)
        modified[#modified + 1] = args
    end

    self.h.createSystem("test.retained.line").overlays.define(function(overlays)
        overlays.createLine("summary.igt", {
            region = "middleRightStack",
            columns = {
                { key = "label", minWidth = 40 },
                { key = "time", minWidth = 80 },
            },
        })
        overlays.onCommit(function(overlay)
            overlay.setLine("summary.igt", { label = "IGT:", time = "01:23.45" })
            overlay.refresh("summary.igt")
        end)
    end)

    self.h.overlays.dispatchCommit("test.retained.line", {})

    lu.assertEquals(modified[#modified - 1].Text, "IGT:")
    lu.assertEquals(modified[#modified].Text, "01:23.45")
end

function TestOverlays_Retained:testSystemOverlayDefineRemovesOmittedDeclarations()
    local destroyed = {}
    self.h.game.destroy = function(args)
        destroyed[#destroyed + 1] = args.Id
    end

    local system = self.h.createSystem("test.retained.omit")
    system.overlays.define(function(overlays)
        overlays.createLine("transient", {
            region = "middleRightStack",
            columns = {
                { key = "text", minWidth = 40 },
            },
        })
    end)
    lu.assertNotNil(next(self.h.rendererState.textElements))

    system.overlays.define(function() end)

    lu.assertNil(next(self.h.rendererState.stackRows))
    lu.assertNil(next(self.h.rendererState.textElements))
    lu.assertTrue(#destroyed > 0)
end

function TestOverlays_Retained:testRetainedTableCapsRowsAndHidesUnusedRows()
    local modified = {}
    local alphas = {}
    self.h.game.modifyTextBox = function(args)
        modified[#modified + 1] = args
    end
    self.h.game.setAlpha = function(args)
        alphas[#alphas + 1] = args
    end

    local host, authorModule = self:createModuleWithOverlays("test.retained.table", function(overlays)
        overlays.createTable("runs", {
            region = "middleRightStack",
            maxRows = 2,
            columns = {
                { key = "label", minWidth = 40 },
                { key = "time", minWidth = 80 },
            },
        })
        overlays.onCommit(function(_, _, overlay)
            overlay.setTable("runs", {
                { key = "one", label = "Run 1", time = "00:01.00" },
                { key = "two", label = "Run 2", time = "00:02.00" },
                { key = "three", label = "Run 3", time = "00:03.00" },
            })
            overlay.refresh("runs")
        end)
    end)
    local ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))
    self.h.overlays.dispatchCommit(host, {})

    local text = {}
    for _, call in ipairs(modified) do
        text[call.Text] = true
    end
    lu.assertTrue(text["Run 1"])
    lu.assertTrue(text["00:01.00"])
    lu.assertTrue(text["Run 2"])
    lu.assertTrue(text["00:02.00"])
    lu.assertNil(text["Run 3"])
    lu.assertNil(text["00:03.00"])
    lu.assertTrue(#alphas > 0)
end

function TestOverlays_Retained:testModuleOverlayCallbacksReceiveStandardRuntimeShape()
    local seen = nil
    local host, authorModule = self:createModuleWithOverlays("test.retained.standard-shape", function(overlays)
        overlays.createLine("line", {
            region = "middleRightStack",
            columns = {
                { key = "text", minWidth = 40 },
            },
        })
        overlays.onCommit(function(callbackHost, runtime, overlay, commit)
            overlay.setLine("line", runtime.data.read("Flag") and "enabled" or "disabled")
            seen = {
                ownerId = callbackHost.getOwnerId(),
                hasLifecycleSetEnabled = type(callbackHost.setEnabled) == "function",
                runtimeValue = runtime.data.read("Flag"),
                statusValue = runtime.status.read("RuntimeFlag"),
                commitValue = commit.reason,
            }
        end)
    end, {
        storage = {
            { type = "bool", alias = "Flag", default = false },
            { type = "bool", alias = "RuntimeFlag", mode = "runtime", default = false, persist = false },
        },
        config = {
            Enabled = true,
            DebugMode = false,
            Flag = true,
        },
    })
    local ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))

    self.h.overlays.dispatchCommit(host, { reason = "test" })

    lu.assertEquals(seen, {
        ownerId = host.getOwnerId(),
        hasLifecycleSetEnabled = false,
        runtimeValue = true,
        statusValue = false,
        commitValue = "test",
    })
end

function TestOverlays_Retained:testModuleOverlayVisibilityReceivesStandardRuntimeShape()
    local lineSeen = nil
    local columnSeen = nil
    local host, authorModule = self:createModuleWithOverlays("test.retained.visibility-shape", function(overlays)
        overlays.createLine("line", {
            region = "middleRightStack",
            visible = function(callbackHost, runtime)
                lineSeen = {
                    ownerId = callbackHost.getOwnerId(),
                    runtimeValue = runtime.data.read("Flag"),
                }
                return runtime.data.read("Flag") == true
            end,
            columns = {
                {
                    key = "text",
                    minWidth = 40,
                    visible = function(callbackHost, runtime)
                        columnSeen = {
                            ownerId = callbackHost.getOwnerId(),
                            runtimeValue = runtime.data.read("Flag"),
                        }
                        return runtime.data.read("Flag") == true
                    end,
                },
            },
        })
    end, {
        storage = {
            { type = "bool", alias = "Flag", default = false },
        },
        config = {
            Enabled = true,
            DebugMode = false,
            Flag = true,
        },
    })
    local ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))

    lu.assertEquals(lineSeen, {
        ownerId = host.getOwnerId(),
        runtimeValue = true,
    })
    lu.assertEquals(columnSeen, lineSeen)
end

function TestOverlays_Retained:testModuleOverlayProjectionOnlyExposesOwnedRefresh()
    local seen = nil
    local host, authorModule = self:createModuleWithOverlays("test.retained.module-refresh-surface", function(overlays)
        overlays.createLine("line", {
            region = "middleRightStack",
            columns = {
                { key = "text", minWidth = 40 },
            },
        })
        overlays.onCommit(function(_, _, overlay)
            seen = {
                refresh = type(overlay.refresh),
                refreshOwned = type(overlay.refreshOwned),
                refreshRegion = overlay.refreshRegion,
                refreshAll = overlay.refreshAll,
            }
        end)
    end)
    local ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))

    self.h.overlays.dispatchCommit(host, {})

    lu.assertEquals(seen, {
        refresh = "function",
        refreshOwned = "function",
        refreshRegion = nil,
        refreshAll = nil,
    })
end

function TestOverlays_Retained:testModuleOwnedRefreshDoesNotEvaluateSiblingVisibility()
    local failOnSiblingVisibility = false
    local siblingRowVisibilityCalls = 0
    local siblingColumnVisibilityCalls = 0
    local rowSiblingHost, rowSiblingAuthorModule = self:createModuleWithOverlays("test.retained.sibling-row-visible", function(overlays)
        overlays.createLine("rowSibling", {
            region = "middleRightStack",
            visible = function()
                siblingRowVisibilityCalls = siblingRowVisibilityCalls + 1
                if failOnSiblingVisibility then
                    error("sibling row visibility should not be evaluated by owned refresh")
                end
                return true
            end,
            columns = {
                { key = "text", minWidth = 40 },
            },
        })
    end)
    local ok, err = rowSiblingAuthorModule.activate()
    lu.assertTrue(ok, tostring(err))
    lu.assertNotNil(rowSiblingHost)

    local columnSiblingHost, columnSiblingAuthorModule = self:createModuleWithOverlays(
        "test.retained.sibling-column-visible",
        function(overlays)
            overlays.createLine("columnSibling", {
                region = "middleRightStack",
                columns = {
                    {
                        key = "text",
                        minWidth = 40,
                        visible = function()
                            siblingColumnVisibilityCalls = siblingColumnVisibilityCalls + 1
                            if failOnSiblingVisibility then
                                error("sibling column visibility should not be evaluated by owned refresh")
                            end
                            return true
                        end,
                    },
                },
            })
        end
    )
    ok, err = columnSiblingAuthorModule.activate()
    lu.assertTrue(ok, tostring(err))
    lu.assertNotNil(columnSiblingHost)

    local host, authorModule = self:createModuleWithOverlays("test.retained.owned-refresh", function(overlays)
        overlays.createLine("owned", {
            region = "middleRightStack",
            columns = {
                { key = "text", minWidth = 40 },
            },
        })
        overlays.onCommit(function(_, _, overlay)
            overlay.setLine("owned", "updated")
            overlay.refresh("owned")
        end)
    end)
    ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))

    failOnSiblingVisibility = true
    self.h.overlays.dispatchCommit(host, {})

    lu.assertTrue(siblingRowVisibilityCalls > 0)
    lu.assertTrue(siblingColumnVisibilityCalls > 0)
end

function TestOverlays_Retained:testModuleRefreshOwnedUpdatesAllOwnedElementsWithoutSiblingVisibility()
    local modified = {}
    self.h.game.modifyTextBox = function(args)
        modified[#modified + 1] = args
    end

    local failOnSiblingVisibility = false
    local siblingHost, siblingAuthorModule = self:createModuleWithOverlays("test.retained.refresh-owned-sibling", function(overlays)
        overlays.createLine("sibling", {
            region = "middleRightStack",
            visible = function()
                if failOnSiblingVisibility then
                    error("sibling visibility should not be evaluated by refreshOwned")
                end
                return true
            end,
            columns = {
                { key = "text", minWidth = 40 },
            },
        })
    end)
    local ok, err = siblingAuthorModule.activate()
    lu.assertTrue(ok, tostring(err))
    lu.assertNotNil(siblingHost)

    local host, authorModule = self:createModuleWithOverlays("test.retained.refresh-owned", function(overlays)
        overlays.createLine("line", {
            region = "middleRightStack",
            columns = {
                { key = "text", minWidth = 40 },
            },
        })
        overlays.createTable("table", {
            region = "middleRightStack",
            maxRows = 2,
            columns = {
                { key = "label", minWidth = 40 },
            },
        })
        overlays.onCommit(function(_, _, overlay)
            overlay.setLine("line", "Line")
            overlay.setTable("table", {
                { key = "one", label = "Row" },
            })
            overlay.refreshOwned()
        end)
    end)
    ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))

    failOnSiblingVisibility = true
    self.h.overlays.dispatchCommit(host, {})

    local text = {}
    for _, call in ipairs(modified) do
        text[call.Text] = true
    end
    lu.assertTrue(text.Line)
    lu.assertTrue(text.Row)
end

function TestOverlays_Retained:testSystemOwnedRefreshDoesNotEvaluateSiblingVisibility()
    local failOnSiblingVisibility = false
    local siblingRowVisibilityCalls = 0
    local siblingColumnVisibilityCalls = 0
    local siblingHost, siblingAuthorModule = self:createModuleWithOverlays("test.retained.system-sibling", function(overlays)
        overlays.createLine("sibling", {
            region = "middleRightStack",
            visible = function()
                siblingRowVisibilityCalls = siblingRowVisibilityCalls + 1
                if failOnSiblingVisibility then
                    error("sibling row visibility should not be evaluated by system owned refresh")
                end
                return true
            end,
            columns = {
                {
                    key = "text",
                    minWidth = 40,
                    visible = function()
                        siblingColumnVisibilityCalls = siblingColumnVisibilityCalls + 1
                        if failOnSiblingVisibility then
                            error("sibling column visibility should not be evaluated by system owned refresh")
                        end
                        return true
                    end,
                },
            },
        })
    end)
    local ok, err = siblingAuthorModule.activate()
    lu.assertTrue(ok, tostring(err))
    lu.assertNotNil(siblingHost)

    self.h.createSystem("test.retained.system-owned-refresh").overlays.define(function(overlays)
        overlays.createLine("system", {
            region = "middleRightStack",
            columns = {
                { key = "text", minWidth = 40 },
            },
        })
        overlays.onCommit(function(overlay)
            overlay.setLine("system", "updated")
            overlay.refresh("system")
        end)
    end)

    failOnSiblingVisibility = true
    self.h.overlays.dispatchCommit("test.retained.system-owned-refresh", {})

    lu.assertTrue(siblingRowVisibilityCalls > 0)
    lu.assertTrue(siblingColumnVisibilityCalls > 0)
end

function TestOverlays_Retained:testRetainedTableRequiresPositiveMaxRows()
    lu.assertErrorMsgContains("maxRows must be a positive integer", function()
        self:createModuleWithOverlays("test.retained.table.invalid", function(overlays)
            overlays.createTable("runs", {
                region = "middleRightStack",
                columns = {
                    { key = "label", minWidth = 40 },
                },
            })
        end)
    end)
end

function TestOverlays_Retained:createDeclaringModule(pluginGuid)
    self.h.harness:writeNativeConfig(pluginGuid, {
        Enabled = true,
        DebugMode = false,
    })
    return self.h.public.createModule({
        pluginGuid = pluginGuid,
        id = "OverlayModule",
        name = "Overlay Module",
    })
end

function TestOverlays_Retained:testModuleOverlayUnknownRegionRejectedAtDeclare()
    local authorModule = self:createDeclaringModule("test.retained.unknown-region")

    lu.assertErrorMsgContains("module.overlays.createLine: unknown region 'nowhereStack'", function()
        authorModule.overlays.createLine("line", { region = "nowhereStack" })
    end)
    lu.assertErrorMsgContains("module.overlays.createTable: unknown region 'nowhereStack'", function()
        authorModule.overlays.createTable("runs", {
            region = "nowhereStack",
            maxRows = 1,
            columns = { { key = "label" } },
        })
    end)
    lu.assertErrorMsgContains("column #2 must be a table", function()
        authorModule.overlays.createLine("columns", { columns = { { key = "label" }, "value" } })
    end)
end

function TestOverlays_Retained:testSystemOverlayUnknownRegionRejectedAtDefine()
    lu.assertErrorMsgContains("system.overlays.createLine: unknown region 'nowhereStack'", function()
        self.h.createSystem("test.retained.system.unknown-region").overlays.define(function(overlays)
            overlays.createLine("line", { region = "nowhereStack" })
        end)
    end)
    lu.assertNil(next(self.h.rendererState.stackRows))
end

function TestOverlays_Retained:testIntervalWhenValidatedAtDeclare()
    local authorModule = self:createDeclaringModule("test.retained.interval.when-invalid")

    lu.assertErrorMsgContains("module.overlays.onInterval: opts.when must be a function", function()
        authorModule.overlays.onInterval("tick", 1.0, function() end, { when = true })
    end)
    lu.assertErrorMsgContains("module.overlays.onInterval: opts must be a table", function()
        authorModule.overlays.onInterval("tick", 1.0, function() end, "always")
    end)
    authorModule.overlays.onInterval("tick", 1.0, function() end, {})
end

function TestOverlays_Retained:testModuleOverlayDeclarationsRejectAfterActivation()
    self.h.harness:writeNativeConfig("test.retained.after-activation", {
        Enabled = true,
        DebugMode = false,
    })
    local authorModule = self.h.public.createModule({
        pluginGuid = "test.retained.after-activation",
        id = "OverlayModule",
        name = "Overlay Module",
    })
    authorModule.overlays.createLine("line", {
        region = "middleRightStack",
        columns = {
            { key = "text", minWidth = 40 },
        },
    })
    authorModule.ui.tab(function() end)
    local ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))

    lu.assertErrorMsgContains("cannot be called after module activation begins", function()
        authorModule.overlays.createLine("late", {
            region = "middleRightStack",
            columns = {
                { key = "text", minWidth = 40 },
            },
        })
    end)
end

function TestOverlays_Retained:installOverlays(host)
    local record = self.h.harness.moduleRegistry.getRecord(host)
    return self.h.overlays.install(host.getOwnerId(), {
        owner = host,
        declarations = record.capabilityInputs.overlays.declarations,
        host = record.host,
        runtime = record.runtime,
    })
end

function TestOverlays_Retained:testInstallTakesExplicitInputsWithoutModuleRecord()
    local ownerId = "test.retained.explicit-install"
    local declarations = self.h.harness.overlaysBundle.authoring.declarations
    local overlayDeclarations = declarations.create()
    declarations.declareLine(overlayDeclarations, "test", "line", {
        region = "middleRightStack",
        columns = {
            { key = "text", minWidth = 40 },
        },
    })
    local seen = nil
    declarations.declareCommit(overlayDeclarations, "test", function(host, runtime, overlay)
        seen = { host = host, runtime = runtime }
        overlay.setLine("line", { text = "explicit" })
    end)
    local owner = {}
    local host = { label = "host" }
    local runtime = { label = "runtime" }

    local receipt = self.h.overlays.install(ownerId, {
        owner = owner,
        declarations = overlayDeclarations,
        host = host,
        runtime = runtime,
    })
    local ok, err = receipt.commit()
    lu.assertTrue(ok, tostring(err))
    self.h.overlays.dispatchCommit(owner, {})

    lu.assertNil(self.h.harness.moduleRegistry.getRecord(owner))
    lu.assertNotNil(self.h.rendererState.stackRows["middleRightStack\0" .. ownerId .. ":current:line"])
    lu.assertIs(seen.host, host)
    lu.assertIs(seen.runtime, runtime)
    lu.assertTrue(receipt.retire())
    lu.assertNil(self.h.rendererState.stackRows["middleRightStack\0" .. ownerId .. ":current:line"])
end

-- Reload boundary: a successor whose activation fails after the overlay receipt committed
-- must hand the previous generation its overlays back, not leave the live module bare.
function TestOverlays_Retained:testActivationFailureRestoresPreviousGenerationOverlays()
    local pluginGuid = "test-retained-rollback-restores-previous"
    local rowKey = "middleRightStack\0" .. pluginGuid .. ":current:shared"
    local function declare(label)
        return function(overlays)
            overlays.createLine("shared", {
                region = "middleRightStack",
                columns = {
                    { key = "text", minWidth = 40 },
                },
            })
            overlays.onCommit(function(_, _, overlay)
                overlay.setLine("shared", { text = label })
            end)
        end
    end
    local firstHost, firstAuthorModule = self:createModuleWithOverlays(pluginGuid, declare("first"))
    local ok, err = firstAuthorModule.activate()
    lu.assertTrue(ok, tostring(err))
    lu.assertNotNil(self.h.rendererState.stackRows[rowKey])

    local _, secondAuthorModule = self:createModuleWithOverlays(pluginGuid, declare("second"), {
        onActivate = function()
            error("second onActivate boom")
        end,
    })
    ok, err = secondAuthorModule.activate()

    lu.assertFalse(ok)
    lu.assertStrContains(err, "second onActivate boom")
    lu.assertIs(self.h.harness.moduleRegistry.getLiveModule(pluginGuid), firstHost)
    local row = self.h.rendererState.stackRows[rowKey]
    lu.assertNotNil(row)
    lu.assertTrue(row.visible())
    local firstRegistry = self.h.retainedState.tableRegistries[firstHost]
    lu.assertNotNil(firstRegistry.elements.shared)

    self.h.overlays.dispatchCommit(firstHost, {})
    lu.assertEquals(firstRegistry.elements.shared.values, { text = "first" })
end

function TestOverlays_Retained:testSystemOverlayProjectionDoesNotExposeOwner()
    local exposedOwner = nil
    self.h.createSystem("test.retained.no-owner").overlays.define(function(overlays)
        overlays.createLine("line", {
            region = "middleRightStack",
            columns = {
                { key = "text", minWidth = 40 },
            },
        })
        overlays.onCommit(function(overlay)
            exposedOwner = overlay.owner
        end)
    end)

    self.h.overlays.dispatchCommit("test.retained.no-owner", {})

    lu.assertNil(exposedOwner)
end

function TestOverlays_Retained:testHostCommitDispatchesOverlaysAfterSettingsObserver()
    local pluginGuid = "test-retained-overlay-commit"
    local order = {}
    local host, authorModule, _, stagedState = self:createModuleWithOverlays(pluginGuid, function(overlays)
        overlays.onCommit(function()
            order[#order + 1] = "overlay"
        end)
    end, {
        storage = {
            { type = "bool", alias = "Flag", default = false },
        },
        config = {
            Enabled = true,
            DebugMode = false,
            Flag = false,
        },
        onCommit = function()
            order[#order + 1] = "commit"
        end,
    })
    local ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))

    stagedState.write("Flag", true)
    ok, err = host.flush()

    lu.assertTrue(ok, tostring(err))
    lu.assertEquals(order, { "commit", "overlay" })
end

function TestOverlays_Retained:testHostCommitDispatchesOverlaysWhenSettingsObserverFails()
    local warnings = self:captureWarnings()
    local pluginGuid = "test-retained-overlay-commit-observer-failure"
    local order = {}
    local host, authorModule, _, stagedState = self:createModuleWithOverlays(pluginGuid, function(overlays)
        overlays.onCommit(function()
            order[#order + 1] = "overlay"
        end)
    end, {
        storage = {
            { type = "bool", alias = "Flag", default = false },
        },
        config = {
            Enabled = true,
            DebugMode = false,
            Flag = false,
        },
        onCommit = function()
            order[#order + 1] = "commit"
            error("commit observer boom")
        end,
    })
    local ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))

    stagedState.write("Flag", true)
    ok, err = host.flush()

    lu.assertTrue(ok, tostring(err))
    lu.assertNil(err)
    lu.assertEquals(order, { "commit", "overlay" })
    lu.assertEquals(#warnings, 1)
    lu.assertStrContains(warnings[1], "lifecycle.on_commit_failed")
    lu.assertStrContains(warnings[1], "commit observer boom")
end

function TestOverlays_Retained:testHostInstallStagesOverlayRowsHiddenUntilCommit()
    local pluginGuid = "test-retained-overlay-staging"
    local ownerId = pluginGuid
    local host = self:createModuleWithOverlays(pluginGuid, function(overlays)
        overlays.createLine("candidate", {
            region = "middleRightStack",
            columns = {
                { key = "text", minWidth = 40 },
            },
        })
    end)
    local pendingRowKey = "middleRightStack\0" .. ownerId .. ":pending:candidate"
    local currentRowKey = "middleRightStack\0" .. ownerId .. ":current:candidate"

    local receipt = self:installOverlays(host)

    lu.assertNil(self.h.rendererState.stackRows[currentRowKey])
    lu.assertNotNil(self.h.rendererState.stackRows[pendingRowKey])
    local stagedRows = 0
    for _, row in pairs(self.h.rendererState.stackRows) do
        stagedRows = stagedRows + 1
        lu.assertFalse(row.visible())
    end
    lu.assertTrue(stagedRows > 0)

    local ok, err = receipt.commit()

    lu.assertTrue(ok, tostring(err))
    lu.assertNil(self.h.rendererState.stackRows[pendingRowKey])
    lu.assertNotNil(self.h.rendererState.stackRows[currentRowKey])
    lu.assertTrue(self.h.rendererState.stackRows[currentRowKey].visible())

    ok, err = receipt.rollback()

    lu.assertTrue(ok, tostring(err))
    lu.assertNil(self.h.rendererState.stackRows[currentRowKey])
end

function TestOverlays_Retained:testHotReloadSameOverlayNameSurvivesOldHostRetirement()
    local pluginGuid = "test-retained-overlay-same-name-reload"
    local ownerId = pluginGuid
    local rowKey = "middleRightStack\0" .. ownerId .. ":current:shared"
    local firstHost, firstAuthorModule = self:createModuleWithOverlays(pluginGuid, function(overlays)
        overlays.createLine("shared", {
            region = "middleRightStack",
            columns = {
                { key = "text", minWidth = 40 },
            },
        })
    end, {
        id = "RetainedSameNameReload",
    })
    local ok, err = firstAuthorModule.activate()
    lu.assertTrue(ok, tostring(err))

    local firstRow = self.h.rendererState.stackRows[rowKey]
    lu.assertNotNil(firstRow)

    local secondHost, secondAuthorModule = self:createModuleWithOverlays(pluginGuid, function(overlays)
        overlays.createLine("shared", {
            region = "middleRightStack",
            columns = {
                { key = "text", minWidth = 40 },
            },
        })
    end, {
        id = "RetainedSameNameReload",
    })
    ok, err = secondAuthorModule.activate()
    lu.assertTrue(ok, tostring(err))

    local secondRow = self.h.rendererState.stackRows[rowKey]
    local firstRegistry = self.h.retainedState.tableRegistries[firstHost]
    local secondRegistry = self.h.retainedState.tableRegistries[secondHost]

    lu.assertEquals(self.h.harness.moduleRegistry.getLiveModule(pluginGuid), secondHost)
    lu.assertNotNil(secondRow)
    lu.assertNotEquals(firstRow, secondRow)
    lu.assertTrue(firstRegistry == nil or firstRegistry.elements.shared == nil)
    lu.assertNotNil(secondRegistry.elements.shared)
end

function TestOverlays_Retained:testRetainedIntervalDispatchesWhenDue()
    local calls = 0
    local _, authorModule = self:createModuleWithOverlays("test.retained.interval", function(overlays)
        overlays.onInterval("tick", 1.0, function()
            calls = calls + 1
        end)
    end)
    local ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))

    self.h.retainedState.dispatchIntervals(0)
    self.h.retainedState.dispatchIntervals(0.5)
    self.h.retainedState.dispatchIntervals(1.1)

    lu.assertEquals(calls, 2)
end

function TestOverlays_Retained:testHostIntervalPredicateReceivesEndpointContext()
    local calls = 0
    local seen = nil
    local callbackEvent = nil
    local host, authorModule
    host, authorModule = self:createModuleWithOverlays("test.retained.interval.when-context", function(overlays)
        overlays.onInterval("tick", 1.0, function(callbackHost, runtime, _, event)
            calls = calls + 1
            callbackEvent = {
                ownerId = callbackHost.getOwnerId(),
                runtimeValue = runtime.data.read("Flag"),
                name = event.name,
                now = event.now,
            }
        end, {
            when = function(callbackHost, runtime, event)
                seen = {
                    ownerId = callbackHost.getOwnerId(),
                    runtimeValue = runtime.data.read("Flag"),
                    name = event.name,
                    now = event.now,
                }
                return callbackHost.getOwnerId() == host.getOwnerId() and runtime.data.read("Flag") == true
            end,
        })
    end, {
        storage = {
            { type = "bool", alias = "Flag", default = false },
        },
        config = {
            Enabled = true,
            DebugMode = false,
            Flag = true,
        },
    })
    local ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))

    self.h.retainedState.dispatchIntervals(2.5)

    lu.assertEquals(calls, 1)
    lu.assertEquals(seen, {
        ownerId = host.getOwnerId(),
        runtimeValue = true,
        name = "tick",
        now = 2.5,
    })
    lu.assertEquals(callbackEvent, seen)
end

function TestOverlays_Retained.testRetainedIntervalDriverUsesInjectedRom()
    local alwaysDrawCallbacks = {}
    local h = createOverlayHarness({
        rom = {
            gui = {
                add_always_draw_imgui = function(callback)
                    alwaysDrawCallbacks[#alwaysDrawCallbacks + 1] = callback
                end,
            },
        },
    })
    h.harness.env.rom = {
        gui = {
            add_always_draw_imgui = function()
                error("global rom used")
            end,
        },
    }
    local baselineCallbacks = #alwaysDrawCallbacks
    local calls = 0
    local _, authorModule = h.createModuleWithOverlays("test.retained.interval.driver", function(overlays)
        overlays.onInterval("tick", 1.0, function()
            calls = calls + 1
        end)
    end)
    local ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))

    lu.assertEquals(#alwaysDrawCallbacks, baselineCallbacks + 1)
    alwaysDrawCallbacks[#alwaysDrawCallbacks]()
    lu.assertEquals(calls, 1)
end

function TestOverlays_Retained.testRetainedIntervalDriverDispatchesThroughReimportedLib()
    local runtimeRoot = {}
    local alwaysDrawCallbacks = {}
    local rom = {
        gui = {
            add_always_draw_imgui = function(callback)
                alwaysDrawCallbacks[#alwaysDrawCallbacks + 1] = callback
            end,
        },
    }
    local first = createOverlayHarness({ runtime = runtimeRoot, rom = rom })
    local baselineCallbacks = #alwaysDrawCallbacks
    local _, authorModule = first.createModuleWithOverlays("test.retained.interval.reload", function(overlays)
        overlays.onInterval("tick", 1.0, function() end)
    end)
    local ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))
    lu.assertEquals(#alwaysDrawCallbacks, baselineCallbacks + 1)
    local intervalDriver = alwaysDrawCallbacks[#alwaysDrawCallbacks]

    local reloadedDispatches = {}
    local second = createOverlayHarness({
        runtime = runtimeRoot,
        rom = rom,
        importOverrides = {
            ["core/overlays/retained_dispatch.lua"] = {
                dispatchCommit = function() end,
                dispatchAfterHook = function() end,
                dispatchIntervals = function(now)
                    reloadedDispatches[#reloadedDispatches + 1] = now
                end,
            },
        },
    })
    _, authorModule = second.createModuleWithOverlays("test.retained.interval.reload", function(overlays)
        overlays.onInterval("tick", 1.0, function() end)
    end)
    ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))

    lu.assertEquals(#alwaysDrawCallbacks, baselineCallbacks + 1)
    intervalDriver()
    lu.assertEquals(#reloadedDispatches, 1)
end

function TestOverlays_Retained:testExplicitOwnerIntervalPredicateRunsOncePerDispatch()
    local whenCalls = 0
    local _, authorModule = self:createModuleWithOverlays("test.retained.interval.once", function(overlays)
        overlays.onInterval("tick", 1.0, function() end, {
            when = function()
                whenCalls = whenCalls + 1
                return true
            end,
        })
    end)
    local ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))

    self.h.retainedState.dispatchIntervals(0)

    lu.assertEquals(whenCalls, 1)
end

function TestOverlays_Retained:testAfterHookObservesResultsWithoutChangingReturn()
    local wrapped = nil
    local observed = nil
    self.h.modutil.Path.Wrap = function(path, handler)
        lu.assertEquals(path, "StartNewRunAfter")
        wrapped = handler
    end

    local pluginGuid = "test-retained-overlay-after-hook"
    local _, authorModule = self:createModuleWithOverlays(pluginGuid, function(overlays)
        overlays.afterHook("StartNewRunAfter", function(_, _, _, event)
            observed = {
                arg = event.args[1],
                result = event.result,
            }
        end)
    end)
    local ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))

    local result = wrapped(function(value)
        return value .. ":base"
    end, "run")

    lu.assertEquals(result, "run:base")
    lu.assertEquals(observed, {
        arg = "run",
        result = "run:base",
    })
end

function TestOverlays_Retained:testAfterHookPreservesNilResultArity()
    local wrapped = nil
    local observed = nil
    self.h.modutil.Path.Wrap = function(path, handler)
        lu.assertEquals(path, "StartNewRunNilResults")
        wrapped = handler
    end

    local _, authorModule = self:createModuleWithOverlays("test-retained-overlay-after-hook-nil-results", function(overlays)
        overlays.afterHook("StartNewRunNilResults", function(_, _, _, event)
            observed = event.results
        end)
    end)
    local ok, err = authorModule.activate()
    lu.assertTrue(ok, tostring(err))

    local first, second, third = wrapped(function()
        return nil, "second", nil
    end)

    lu.assertNil(first)
    lu.assertEquals(second, "second")
    lu.assertNil(third)
    lu.assertEquals(observed.n, 3)
    lu.assertNil(observed[1])
    lu.assertEquals(observed[2], "second")
    lu.assertNil(observed[3])
end

function TestOverlays_Retained:testSystemOverlayDoesNotExposeHookOrIntervalEvents()
    self.h.createSystem("test.retained.system.surface").overlays.define(function(overlays)
        lu.assertNil(overlays.afterHook)
        lu.assertNil(overlays.onInterval)
        lu.assertNil(overlays.createTable)
    end)
end

function TestOverlays_Retained:testHostAfterHookIsRemovedWhenOmitted()
    local wrapped = nil
    local wrapCalls = 0
    local observed = false
    local pluginGuid = "test-retained-host-after-omit"
    self.h.modutil.Path.Wrap = function(path, handler)
        lu.assertEquals(path, "StartNewRunOmit")
        wrapCalls = wrapCalls + 1
        wrapped = handler
    end

    local _, firstAuthorModule = self:createModuleWithOverlays(pluginGuid, function(overlays)
        overlays.afterHook("StartNewRunOmit", function()
            observed = true
        end)
    end)
    local ok, err = firstAuthorModule.activate()
    lu.assertTrue(ok, tostring(err))

    local _, secondAuthorModule = self:createModuleWithOverlays(pluginGuid, function() end)
    ok, err = secondAuthorModule.activate()
    lu.assertTrue(ok, tostring(err))

    local result = wrapped(function(value)
        return value .. ":base"
    end, "run")

    lu.assertEquals(wrapCalls, 1)
    lu.assertEquals(result, "run:base")
    lu.assertFalse(observed)
end

function TestOverlays_Retained:testHostAfterHookRollsBackOnActivationFailure()
    local wrapped = nil
    local observed = nil
    local pluginGuid = "test-retained-host-after-rollback"
    self.h.modutil.Path.Wrap = function(path, handler)
        lu.assertEquals(path, "StartNewRunRollback")
        wrapped = handler
    end

    local _, firstAuthorModule = self:createModuleWithOverlays(pluginGuid, function(overlays)
        overlays.afterHook("StartNewRunRollback", function()
            observed = "first"
        end)
    end)
    local ok, err = firstAuthorModule.activate()
    lu.assertTrue(ok, tostring(err))

    local _, secondAuthorModule = self:createModuleWithOverlays(pluginGuid, function(overlays)
        overlays.afterHook("StartNewRunRollback", function()
            observed = "second"
        end)
    end, {
        patchMutation = function()
            error("rollback after overlay hook")
        end,
    })
    ok, err = secondAuthorModule.activate()

    lu.assertFalse(ok)
    lu.assertStrContains(err, "rollback after overlay hook")

    wrapped(function(value)
        return value .. ":base"
    end, "run")

    lu.assertEquals(observed, "first")
end

function TestOverlays_Retained:installAfterHookGenerations(pluginGuid, path)
    local wrapped = nil
    local observed = {}
    self.h.modutil.Path.Wrap = function(_, handler)
        wrapped = handler
    end
    local hosts, receipts = {}, {}
    for _, label in ipairs({ "first", "second" }) do
        hosts[label] = self:createModuleWithOverlays(pluginGuid, function(overlays)
            overlays.afterHook(path, function()
                observed[#observed + 1] = label
            end)
        end)
        receipts[label] = self:installOverlays(hosts[label])
        local ok, err = receipts[label].commit()
        lu.assertTrue(ok, tostring(err))
    end
    local function call()
        wrapped(function(value)
            return value
        end, "run")
    end
    return hosts, receipts, observed, call
end

function TestOverlays_Retained:getHookOwner(pluginGuid)
    return self.h.harness.imports["core/hooks/dispatchers.lua"].getCurrentOwner(pluginGuid)
end

-- Overlay rollback hands the after-hook owner slot back to the displaced generation;
-- retire never does.
function TestOverlays_Retained:testHostAfterHookReceiptRollbackRestoresDisplacedHookOwner()
    local pluginGuid = "test-retained-after-receipt-rollback"
    local hosts, receipts = self:installAfterHookGenerations(pluginGuid, "StartNewRunReceiptRollback")
    lu.assertIs(self:getHookOwner(pluginGuid), hosts.second)

    local ok, err = receipts.second.rollback()

    lu.assertTrue(ok, tostring(err))
    lu.assertIs(self:getHookOwner(pluginGuid), hosts.first)
end

function TestOverlays_Retained:testHostAfterHookReceiptRetireDoesNotRestoreDisplacedHookOwner()
    local pluginGuid = "test-retained-after-receipt-retire"
    local _, receipts, observed, call = self:installAfterHookGenerations(pluginGuid, "StartNewRunReceiptRetire")

    local ok, err = receipts.second.retire()
    lu.assertTrue(ok, tostring(err))
    call()

    lu.assertNil(self:getHookOwner(pluginGuid))
    lu.assertEquals(observed, {})
end

function TestOverlays_Retained:testActivationFailureRollsBackOverlayDeclarations()
    local pluginGuid = "test-retained-rollback"
    local firstHost, firstAuthorModule = self:createModuleWithOverlays(pluginGuid, function(overlays)
        overlays.createLine("stable", {
            region = "middleRightStack",
            columns = {
                { key = "text", minWidth = 40 },
            },
        })
    end, {
        id = "RetainedRollback",
    })
    local ok, err = firstAuthorModule.activate()
    lu.assertTrue(ok, tostring(err))

    local _, secondAuthorModule = self:createModuleWithOverlays(pluginGuid, function(overlays)
        overlays.createLine("replacement", {
            region = "middleRightStack",
            columns = {
                { key = "text", minWidth = 40 },
            },
        })
    end, {
        id = "RetainedRollback",
        patchMutation = function()
            error("rollback after overlays")
        end,
    })

    ok, err = secondAuthorModule.activate()

    lu.assertFalse(ok)
    lu.assertStrContains(err, "rollback after overlays")
    local retained = self.h.retainedState.tableRegistries[firstHost]
    lu.assertNotNil(retained.elements.stable)
    lu.assertNil(retained.elements.replacement)
    lu.assertEquals(self.h.harness.moduleRegistry.getLiveModule(pluginGuid), firstHost)
end
