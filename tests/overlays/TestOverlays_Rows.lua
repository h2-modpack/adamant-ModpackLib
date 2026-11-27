local lu = require("luaunit")
local createOverlayHarness = require("tests/harness/create_overlay_harness")

TestOverlays_Rows = {}

function TestOverlays_Rows:setUp()
    self.h = createOverlayHarness()
    self.alpha, self.texts, self.created, self.destroyed, self.modified = {}, {}, {}, {}, {}
    self.h.game.setAlpha = function(args) self.alpha[args.Id] = args.Fraction end
    self.h.game.modifyTextBox = function(args)
        self.texts[args.Id] = args.Text
        self.modified[#self.modified + 1] = args
    end
    self.h.game.destroy = function(args) self.destroyed[#self.destroyed + 1] = args.Id end
    local createComponent = self.h.game.createComponentFromData
    self.h.game.createComponentFromData = function(componentData, data)
        self.created[#self.created + 1] = data
        return createComponent(componentData, data)
    end
end

function TestOverlays_Rows:tearDown()
    if self.restoreWarnings then
        self.restoreWarnings()
        self.restoreWarnings = nil
    end
end

function TestOverlays_Rows:captureWarnings()
    local warnings = {}
    local previousPrint = self.h.harness.env.print
    self.h.harness.env.print = function(msg)
        warnings[#warnings + 1] = msg
    end
    self.restoreWarnings = function()
        self.h.harness.env.print = previousPrint
    end
    return warnings
end

-- Activates a module with one rows element `name`; `self.rows` is projected on every commit.
function TestOverlays_Rows:activateRows(spec, pluginGuid)
    self.rows = {}
    local host, author = self.h.createModuleWithOverlays(pluginGuid or "test.rows", function(overlays)
        overlays.createRows("guide", spec)
        overlays.onCommit(function(_, _, overlay)
            overlay.setRows("guide", self.rows)
            overlay.refresh("guide")
        end)
    end)
    local ok, err = author.activate()
    lu.assertTrue(ok, tostring(err))
    self.host = host
    return host
end

function TestOverlays_Rows:project(rows)
    self.rows = rows
    self.h.overlays.dispatchCommit(self.host, {})
end

function TestOverlays_Rows:component(row, segment)
    return self.h.game.hudScreen.Components["AdamantOverlay_Guide_" .. row .. "_" .. segment]
end

function TestOverlays_Rows:data(row, segment)
    return self.h.game.screenData.HUD.ComponentData["AdamantOverlay_Guide_" .. row .. "_" .. segment]
end

function TestOverlays_Rows:shown(row, segment)
    local component = self:component(row, segment)
    return component ~= nil and self.alpha[component.Id] == 1
end

local function icon(name, width, extra)
    local segment = { icon = name, width = width, scale = 0.5 }
    for key, value in pairs(extra or {}) do
        segment[key] = value
    end
    return segment
end

function TestOverlays_Rows:testRightAnchoredSegmentsPackAgainstTheEdge()
    self:activateRows({ componentName = "Guide", maxRows = 4, segmentGap = 4 })
    self:project({
        { segments = { { text = "Choose #23" } } },
        { segments = { { text = "Choose #2" }, icon("Boon", 24) } },
        { segments = { { text = "Take" }, icon("Boon", 24), icon("Gold", 30, { suffix = "x2", scale = 1.5 }) } },
        { segments = { { text = "Buy" }, icon("A", 20), icon("B", 20), icon("C", 20) } },
    })

    local expected = {
        { 10 },
        { 38, 10 },
        { 72, 44, 10 },
        { 82, 58, 34, 10 },
    }
    for row, offsets in ipairs(expected) do
        for segment, rightOffset in ipairs(offsets) do
            local data = self:data(row, segment)
            lu.assertEquals(data.RightOffset, rightOffset, row .. ":" .. segment)
            lu.assertEquals(data.Y, self:data(row, 1).Y, row .. ":" .. segment)
            lu.assertEquals(data.TextArgs.Justification, "Right")
            lu.assertTrue(self:shown(row, segment), row .. ":" .. segment)
        end
        lu.assertNil(self:component(row, #offsets + 1))
    end
    lu.assertEquals(self.texts[self:component(1, 1).Id], "Choose #23")
    lu.assertEquals(self.texts[self:component(3, 2).Id], "{!Icons.Boon}")
    lu.assertEquals(self.texts[self:component(3, 3).Id], "{!Icons.Gold}x2")
    lu.assertNil(self:data(3, 1).TextArgs.TextSymbolScale)
    lu.assertEquals(self:data(3, 3).TextArgs.TextSymbolScale, 1.5)
    local createdScales = {}
    for _, data in ipairs(self.created) do
        createdScales[data.TextArgs.TextSymbolScale or "none"] = true
    end
    lu.assertEquals(createdScales, { none = true, [0.5] = true, [1.5] = true })
end

function TestOverlays_Rows:testScaleChangeRecreatesOnlyThatSegment()
    self:activateRows({ componentName = "Guide", maxRows = 1, segmentGap = 4 })
    self:project({ { segments = { { text = "Take" }, icon("Boon", 24), icon("Gold", 30) } } })
    local textId, boonId, goldId = self:component(1, 1).Id, self:component(1, 2).Id, self:component(1, 3).Id
    self.created, self.modified = {}, {}

    self:project({ { segments = { { text = "Take" }, icon("Boon", 24), icon("Gold", 30, { scale = 2 }) } } })

    lu.assertEquals(self.destroyed, { goldId })
    lu.assertEquals(#self.created, 1)
    lu.assertEquals(self.created[1].TextArgs.TextSymbolScale, 2)
    lu.assertEquals(self:component(1, 1).Id, textId)
    lu.assertEquals(self:component(1, 2).Id, boonId)
    lu.assertNotEquals(self:component(1, 3).Id, goldId)
    lu.assertEquals(self.texts[self:component(1, 3).Id], "{!Icons.Gold}")
    lu.assertTrue(self:shown(1, 3))
end

function TestOverlays_Rows:testOffsetShiftsOnlyThatSegmentsBox()
    self:activateRows({ componentName = "Guide", maxRows = 1, segmentGap = 4 })
    self:project({ { segments = { { text = "Take" }, icon("Boon", 24, { offset = 3 }), icon("Gold", 30, { offset = -2 }) } } })
    lu.assertEquals(self:data(1, 3).RightOffset, 10 + 2)
    lu.assertEquals(self:data(1, 2).RightOffset, 44 - 3)
    lu.assertEquals(self:data(1, 1).RightOffset, 72)
    local textId, boonId, goldId = self:component(1, 1).Id, self:component(1, 2).Id, self:component(1, 3).Id
    self.created = {}

    self:project({ { segments = { { text = "Take" }, icon("Boon", 24, { offset = 5 }), icon("Gold", 30, { offset = -2 }) } } })

    lu.assertEquals(self.destroyed, { boonId })
    lu.assertEquals(#self.created, 1)
    lu.assertEquals(self:data(1, 2).RightOffset, 44 - 5)
    lu.assertEquals(self:component(1, 1).Id, textId)
    lu.assertEquals(self:component(1, 3).Id, goldId)
    lu.assertEquals(self.texts[self:component(1, 2).Id], "{!Icons.Boon}")
    lu.assertTrue(self:shown(1, 2))
end

function TestOverlays_Rows:testCenteredOffsetShiftsOnlyThatSegment()
    self:activateRows({ componentName = "Guide", region = "centerLowerStack", maxRows = 1, segmentGap = 4 })
    self:project({ { segments = { { text = "Take", width = 40 }, icon("Boon", 20, { offset = -6 }) } } })

    lu.assertEquals(self:data(1, 1).X, 960 - 32 + 20)
    lu.assertEquals(self:data(1, 2).X, 960 - 32 + 40 + 4 + 10 - 6)
end

function TestOverlays_Rows:testTextOnlyChangeModifiesTheTextBox()
    self:activateRows({ componentName = "Guide", maxRows = 1, segmentGap = 4 })
    self:project({ { segments = { { text = "Choose #2" }, icon("Boon", 24) } } })
    self.created, self.modified = {}, {}

    self:project({ { segments = { { text = "Choose #3" }, icon("Boon", 24) } } })

    lu.assertEquals(self.destroyed, {})
    lu.assertEquals(self.created, {})
    lu.assertEquals(self.modified, { { Id = self:component(1, 1).Id, Text = "Choose #3" } })
end

function TestOverlays_Rows:testSegmentCountChangesShrinkAndGrowTheRow()
    self:activateRows({ componentName = "Guide", maxRows = 1, segmentGap = 4 })
    local full = { { segments = { { text = "Buy" }, icon("A", 20), icon("B", 20), icon("C", 20) } } }
    self:project(full)

    self:project({ { segments = { { text = "Buy" }, icon("A", 20) } } })
    lu.assertEquals(self:data(1, 2).RightOffset, 10)
    lu.assertEquals(self:data(1, 1).RightOffset, 34)
    lu.assertEquals(self.texts[self:component(1, 2).Id], "{!Icons.A}")
    lu.assertTrue(self:shown(1, 1))
    lu.assertTrue(self:shown(1, 2))
    lu.assertFalse(self:shown(1, 3))
    lu.assertFalse(self:shown(1, 4))

    self:project({ { segments = {} } })
    for segment = 1, 4 do
        lu.assertFalse(self:shown(1, segment), segment)
    end

    self:project(full)
    local offsets = { 82, 58, 34, 10 }
    for segment, rightOffset in ipairs(offsets) do
        lu.assertEquals(self:data(1, segment).RightOffset, rightOffset)
        lu.assertTrue(self:shown(1, segment), segment)
    end
    lu.assertEquals(self.texts[self:component(1, 4).Id], "{!Icons.C}")
end

function TestOverlays_Rows:testRowsBeyondTheProjectionHideAndCapAtMaxRows()
    self:activateRows({ componentName = "Guide", maxRows = 2 })
    self:project({
        { segments = { { text = "One" } } },
        { segments = { { text = "Two" } } },
        { segments = { { text = "Three" } } },
    })
    lu.assertTrue(self:shown(1, 1))
    lu.assertTrue(self:shown(2, 1))
    lu.assertNil(self:component(3, 1))
    lu.assertEquals(self:data(2, 1).Y, self:data(1, 1).Y + 28 + 4)

    self:project({ { segments = { { text = "One" } } } })
    lu.assertTrue(self:shown(1, 1))
    lu.assertFalse(self:shown(2, 1))
end

function TestOverlays_Rows:testCenteredRowsCenterTheirTotalWidth()
    self:activateRows({ componentName = "Guide", region = "centerLowerStack", maxRows = 1, segmentGap = 4 })
    self:project({ { segments = { { text = "Take", width = 40 }, icon("Boon", 20) } } })

    lu.assertEquals(self:data(1, 1).X, 960 - 32 + 20)
    lu.assertEquals(self:data(1, 2).X, 960 - 32 + 40 + 4 + 10)
    lu.assertEquals(self:data(1, 2).TextArgs.Justification, "Center")
    lu.assertTrue(self:shown(1, 2))
end

function TestOverlays_Rows:testSegmentsFollowHudVisibilitySuppressionAndVictory()
    local hooks = {}
    self.h.modutil.Path.Wrap = function(path, handler) hooks[path] = handler end
    local visible = true
    self:activateRows({ componentName = "Guide", maxRows = 1, visible = function() return visible end })
    self:project({ { segments = { { text = "Take" }, icon("Boon", 24) } } })
    local function assertShown(expected)
        lu.assertEquals(self:shown(1, 1), expected)
        lu.assertEquals(self:shown(1, 2), expected)
    end
    assertShown(true)

    self.h.game.showingCombatUI = false
    self.h.overlays.dispatchCommit(self.host, {})
    assertShown(false)
    self.h.game.showingCombatUI = true
    self.h.overlays.dispatchCommit(self.host, {})
    assertShown(true)

    local token = self.h.overlays.suppressForUi()
    assertShown(false)
    token.release()
    assertShown(true)

    hooks.OnScreenOpened(function(screen) self.h.game.activeScreens[screen.Name] = screen end, { Name = "RunClear" })
    assertShown(false)
    hooks.OnScreenCloseFinished(function(screen) self.h.game.activeScreens[screen.Name] = nil end,
        { Name = "RunClear" })
    assertShown(true)

    visible = false
    self.h.overlays.dispatchCommit(self.host, {})
    assertShown(false)
end

function TestOverlays_Rows:testIndependentRowsStayShownWhileTheHudHides()
    self:activateRows({ componentName = "Guide", maxRows = 1, hudVisibility = "independent" })
    self:project({ { segments = { { text = "Take" }, icon("Boon", 24) } } })
    self.h.game.showingCombatUI = false
    self.h.overlays.dispatchCommit(self.host, {})
    lu.assertTrue(self:shown(1, 1))
    lu.assertTrue(self:shown(1, 2))
end

function TestOverlays_Rows:testReactivationReplacesThePreviousGenerationsSegments()
    self:activateRows({ componentName = "Guide", maxRows = 1 }, "test.rows.reload")
    self:project({ { segments = { { text = "Take" }, icon("Boon", 24) } } })
    local oldIds = { self:component(1, 1).Id, self:component(1, 2).Id }

    self:activateRows({ componentName = "Guide", maxRows = 1 }, "test.rows.reload")
    for _, id in ipairs(oldIds) do
        lu.assertTrue(self.destroyed[1] == id or self.destroyed[2] == id, tostring(id))
    end
    self:project({ { segments = { { text = "Take" }, icon("Boon", 24) } } })
    lu.assertTrue(self:shown(1, 1))
    lu.assertTrue(self:shown(1, 2))
    lu.assertEquals(self.texts[self:component(1, 2).Id], "{!Icons.Boon}")
end

function TestOverlays_Rows:testInvalidRowsWarnAndRenderBlank()
    self:activateRows({ componentName = "Guide", maxRows = 2, segmentGap = 4 })
    self:project({ { segments = { { text = "Take" }, icon("Boon", 24) } }, { segments = { { text = "Ok" } } } })
    local warnings = self:captureWarnings()

    local invalid = {
        { segments = { { text = "Take" }, icon("Bad-Name", 24) } },
        { segments = { { text = "Take" }, { icon = "Boon" } } },
        { segments = { { text = "Take", icon = "Boon" } } },
        { segments = { icon("Boon", 24, { scale = 0 }) } },
        { segments = { icon("Boon", 24, { suffix = 2 }) } },
        { segments = { icon("Boon", 24, { offset = "3" }) } },
        { segments = { icon("Boon", 24, { offset = 0 / 0 }) } },
        { segments = { icon("Boon", 24, { offset = math.huge }) } },
        { segments = { { text = "Take", width = -1 } } },
        { segments = { {} } },
        { segments = { "Take" } },
        "Take",
    }
    for index, row in ipairs(invalid) do
        self:project({ row, { segments = { { text = "Ok" } } } })
        lu.assertEquals(#warnings, index, tostring(index))
        lu.assertStrContains(warnings[index], "overlays.invalid_rows")
        lu.assertFalse(self:shown(1, 1), tostring(index))
        lu.assertFalse(self:shown(1, 2), tostring(index))
        lu.assertTrue(self:shown(2, 1), tostring(index))
    end
    lu.assertStrContains(warnings[1], "row #1 segment #2 icon must be an identifier")
    lu.assertStrContains(warnings[2], "width is required after the first segment")
    lu.assertStrContains(warnings[6], "row #1 segment #1 offset must be a finite number")

    self:project("rows")
    lu.assertStrContains(warnings[#warnings], "rows must be an array")
    lu.assertFalse(self:shown(2, 1))
end

function TestOverlays_Rows:testCenteredRowsRequireEveryWidth()
    self:activateRows({ componentName = "Guide", region = "centerLowerStack", maxRows = 1 })
    local warnings = self:captureWarnings()
    self:project({ { segments = { { text = "Take" }, icon("Boon", 24) } } })
    lu.assertStrContains(warnings[1], "row #1 segment #1 width is required in a centered region")
    lu.assertFalse(self:shown(1, 1))
end

function TestOverlays_Rows:testInvalidRowsSpecRejectedAtDeclare()
    local function declare(spec)
        self.h.createModuleWithOverlays("test.rows.invalid", function(overlays)
            overlays.createRows("guide", spec)
        end)
    end
    lu.assertErrorMsgContains("module.overlays.createRows: maxRows must be a positive integer", function()
        declare({})
    end)
    lu.assertErrorMsgContains("segmentGap must be a non-negative number", function()
        declare({ maxRows = 1, segmentGap = -1 })
    end)
    lu.assertErrorMsgContains("textArgs must be a table", function()
        declare({ maxRows = 1, textArgs = "Font" })
    end)
    lu.assertErrorMsgContains("unknown region 'nowhereStack'", function()
        declare({ maxRows = 1, region = "nowhereStack" })
    end)
end

function TestOverlays_Rows:testModuleSurfaceDeclaresRows()
    self.h.harness:writeNativeConfig("test.rows.surface", { Enabled = true, DebugMode = false })
    local author = self.h.public.createModule({
        pluginGuid = "test.rows.surface",
        id = "RowsModule",
        name = "Rows Module",
    })
    author.overlays.createRows("guide", { maxRows = 1 })
    lu.assertErrorMsgContains("module.overlays.createRows: maxRows must be a positive integer", function()
        author.overlays.createRows("other", {})
    end)
end
