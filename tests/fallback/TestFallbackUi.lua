local lu = require("luaunit")
local createFallbackUiHarness = require("tests/harness/create_fallback_ui_harness")

TestFallbackUi = {}

local PLUGIN_GUID = "test-fallback-ui-module"

local function makeHost(opts)
    opts = opts or {}
    local calls = {
        setEnabled = {},
        setDebugMode = {},
        resync = 0,
        reloadFromConfig = 0,
        drawTab = 0,
        drawHeader = 0,
        commitIfDirty = 0,
        sequence = {},
    }
    local uiLayout = opts.uiLayout or { hasHeader = false }
    local enabled = opts.enabled ~= false
    local debugMode = opts.debugMode == true
    local host = {
        calls = calls,
        getOwnerId = function()
            return opts.pluginGuid or PLUGIN_GUID
        end,
        getModuleId = function()
            return opts.id or "FallbackUiTest"
        end,
        getPackId = function()
            return opts.modpack
        end,
        getMeta = function()
            return {
                name = opts.name or "Fallback UI Test",
            }
        end,
        affectsRunData = function()
            return opts.affectsRunData == true
        end,
        read = function(alias)
            if alias == "Enabled" then
                return enabled
            elseif alias == "DebugMode" then
                return debugMode
            end
            return nil
        end,
        isEnabled = function()
            return enabled
        end,
        setEnabled = function(value)
            calls.setEnabled[#calls.setEnabled + 1] = value
            if opts.setEnabledFails then
                return false, "enable boom"
            end
            if opts.setEnabledDoesNotMutate ~= true then
                enabled = value == true
            end
            return true, nil
        end,
        setDebugMode = function(value)
            calls.setDebugMode[#calls.setDebugMode + 1] = value
            if opts.setDebugModeDoesNotMutate ~= true then
                debugMode = value == true
            end
        end,
        resync = function()
            calls.resync = calls.resync + 1
        end,
        reloadFromConfig = function()
            calls.reloadFromConfig = calls.reloadFromConfig + 1
            if opts.reloadEnabled ~= nil then
                enabled = opts.reloadEnabled == true
            end
            if opts.reloadDebugMode ~= nil then
                debugMode = opts.reloadDebugMode == true
            end
        end,
        getUiLayout = function()
            return uiLayout
        end,
        drawHeader = function()
            calls.drawHeader = calls.drawHeader + 1
            calls.sequence[#calls.sequence + 1] = "header"
        end,
        readTabState = function(index)
            return (opts.tabStates or {})[index]
        end,
        drawTab = function(index)
            calls.drawTab = calls.drawTab + 1
            calls.sequence[#calls.sequence + 1] = "tab:" .. tostring(index)
            if opts.drawTabThrows then
                error("draw tab boom")
            end
        end,
        commitIfDirty = function()
            calls.commitIfDirty = calls.commitIfDirty + 1
            calls.sequence[#calls.sequence + 1] = "commit"
            return true, nil, opts.committed == true
        end,
    }
    return host
end

local function makeImgui(opts)
    opts = opts or {}
    local calls = {
        setNextWindowSize = 0,
        begin = 0,
        endWindow = 0,
        beginMenu = 0,
        endMenu = 0,
        stylePushed = 0,
        stylePopped = 0,
        separator = 0,
        spacing = 0,
        sameLine = 0,
        getCursorPosX = 0,
        setCursorPosX = {},
        checkboxLabels = {},
        checkboxCurrents = {},
        textDisabled = {},
        buttons = {},
        tabs = {},
        order = {},
    }
    local checkboxValues = opts.checkboxValues or {}
    local buttonClicks = opts.buttonClicks or {}
    local imgui = {
        calls = calls,
        SetNextWindowSize = function(width, height, cond)
            calls.setNextWindowSize = calls.setNextWindowSize + 1
            calls.windowSize = { width = width, height = height, cond = cond }
        end,
        Begin = function(title, showWindow)
            calls.begin = calls.begin + 1
            calls.title = title
            calls.showWindow = showWindow
            return opts.open ~= false, opts.shouldDraw ~= false
        end,
        End = function()
            calls.endWindow = calls.endWindow + 1
        end,
        PushStyleColor = function()
            calls.stylePushed = calls.stylePushed + 1
        end,
        PopStyleColor = function(count)
            calls.stylePopped = calls.stylePopped + (count or 1)
        end,
        Checkbox = function(label, current)
            calls.order[#calls.order + 1] = "checkbox:" .. label
            calls.checkboxLabels[#calls.checkboxLabels + 1] = label
            calls.checkboxCurrents[#calls.checkboxCurrents + 1] = current
            local nextValue = checkboxValues[label]
            if nextValue == nil then
                return current, false
            end
            return nextValue, true
        end,
        Button = function(label)
            calls.buttons[#calls.buttons + 1] = label
            return buttonClicks[label] == true
        end,
        Separator = function()
            calls.separator = calls.separator + 1
        end,
        Spacing = function()
            calls.spacing = calls.spacing + 1
        end,
        SameLine = function()
            calls.sameLine = calls.sameLine + 1
        end,
        GetCursorPosX = function()
            calls.getCursorPosX = calls.getCursorPosX + 1
            return 100
        end,
        SetCursorPosX = function(x)
            calls.setCursorPosX[#calls.setCursorPosX + 1] = x
        end,
        TextDisabled = function(label)
            calls.textDisabled[#calls.textDisabled + 1] = label
        end,
        BeginTabBar = function(id)
            calls.order[#calls.order + 1] = "tabbar:" .. id
            return true
        end,
        EndTabBar = function()
            calls.order[#calls.order + 1] = "endtabbar"
        end,
        -- Without `opts.selectedTab` every tab reports selected, so one frame draws both tabs.
        BeginTabItem = function(label)
            calls.order[#calls.order + 1] = "tab:" .. label
            calls.tabs[#calls.tabs + 1] = label
            return opts.selectedTab == nil or string.find(label, "###" .. opts.selectedTab, 1, true) ~= nil
        end,
        EndTabItem = function()
            calls.order[#calls.order + 1] = "endtab"
        end,
        BeginMenu = function(label)
            calls.beginMenu = calls.beginMenu + 1
            calls.menuLabel = label
            return opts.menuOpen ~= false
        end,
        MenuItem = function(label)
            calls.menuItem = label
            return opts.menuClicked == true
        end,
        EndMenu = function()
            calls.endMenu = calls.endMenu + 1
        end,
    }
    return imgui, calls
end

local function createBridge(h, pluginGuid)
    local bridge = nil
    h.fallbackUi.attachGuiOnce(pluginGuid or PLUGIN_GUID, function(ui)
        bridge = ui
    end)
    return bridge
end

function TestFallbackUi:setUp()
    self.h = createFallbackUiHarness()
    self.h:captureWarnings()
end

function TestFallbackUi:tearDown()
    self.h:restoreWarnings()
end

function TestFallbackUi:testAttachGuiOnceRequiresRegisterCallback()
    local module = self.h.public.createModule({
        pluginGuid = PLUGIN_GUID,
        modpack = "fallback-pack",
        id = "FallbackUiTest",
        name = "Fallback UI Test",
    })
    lu.assertErrorMsgContains("register must be a function", function()
        module.fallbackUi.attachGuiOnce()
    end)
end

function TestFallbackUi:testBridgeCallbacksNoOpBeforeRuntimeExists()
    local bridge = nil
    self.h.fallbackUi.attachGuiOnce(PLUGIN_GUID, function(ui)
        bridge = ui
    end)

    local okMenu, errMenu = pcall(bridge.addMenuBar)
    local okRender, errRender = pcall(bridge.renderWindow)
    local okClosed, errClosed = pcall(bridge.handleGuiClosed)

    lu.assertTrue(okMenu, errMenu)
    lu.assertTrue(okRender, errRender)
    lu.assertTrue(okClosed, errClosed)
end

function TestFallbackUi:testCreatesRuntimeWhenModuleIsNotCoordinated()
    local host = makeHost({ modpack = "fallback-pack" })
    self.h.coordinator.register("fallback-pack", nil)

    local runtime = self.h:installFallbackRuntime(host)

    lu.assertEquals(type(runtime.renderWindow), "function")
    lu.assertEquals(type(runtime.addMenuBar), "function")
    lu.assertEquals(type(runtime.handleGuiClosed), "function")
end

function TestFallbackUi:testBridgeDispatchesInstalledRuntime()
    local bridge = createBridge(self.h)
    local host = makeHost({ modpack = "fallback-pack" })
    self.h.coordinator.register("fallback-pack", nil)
    local imgui = makeImgui({ menuClicked = true })
    self.h.rom.ImGui = imgui

    self.h:installFallbackRuntime(host)
    bridge.addMenuBar()
    bridge.renderWindow()

    lu.assertEquals(host.calls.drawTab, 1)
end

function TestFallbackUi:testDisabledFallbackRuntimeCollapsesModuleBody()
    local bridge = createBridge(self.h)
    local host = makeHost({ modpack = "fallback-pack", enabled = false })
    self.h.coordinator.register("fallback-pack", nil)
    local imgui, calls = makeImgui({ menuClicked = true })
    self.h.rom.ImGui = imgui

    self.h:installFallbackRuntime(host)
    bridge.addMenuBar()
    bridge.renderWindow()

    lu.assertEquals(calls.checkboxLabels, { "Enabled" })
    lu.assertEquals(calls.tabs, {})
    lu.assertEquals(host.calls.drawTab, 0)
    lu.assertEquals(host.calls.commitIfDirty, 0)
end

function TestFallbackUi:testEnablingFallbackRuntimeOpensModuleBodyInSameFrame()
    local bridge = createBridge(self.h)
    local host = makeHost({ modpack = "fallback-pack", enabled = false })
    self.h.coordinator.register("fallback-pack", nil)
    local imgui = makeImgui({
        menuClicked = true,
        checkboxValues = {
            Enabled = true,
        },
    })
    self.h.rom.ImGui = imgui

    self.h:installFallbackRuntime(host)
    bridge.addMenuBar()
    bridge.renderWindow()

    lu.assertEquals(host.calls.setEnabled, { true })
    lu.assertEquals(host.calls.drawTab, 1)
    lu.assertEquals(host.calls.commitIfDirty, 1)
end

function TestFallbackUi:testFallbackRuntimeSnapshotsControlsWithoutReloadingConfig()
    local bridge = createBridge(self.h)
    local host = makeHost({
        modpack = "fallback-pack",
        enabled = true,
        debugMode = true,
        reloadEnabled = false,
        reloadDebugMode = false,
    })
    self.h.coordinator.register("fallback-pack", nil)
    local imgui, calls = makeImgui({ menuClicked = true })
    self.h.rom.ImGui = imgui

    self.h:installFallbackRuntime(host)
    bridge.addMenuBar()
    bridge.renderWindow()
    bridge.renderWindow()

    lu.assertEquals(host.calls.reloadFromConfig, 0)
    lu.assertEquals(calls.checkboxCurrents, { true, true, true, true })
    lu.assertEquals(host.calls.drawTab, 2)
end

function TestFallbackUi:testFallbackRuntimeStagesEnabledLocallyAfterToggle()
    local bridge = createBridge(self.h)
    local host = makeHost({
        modpack = "fallback-pack",
        enabled = false,
        setEnabledDoesNotMutate = true,
    })
    self.h.coordinator.register("fallback-pack", nil)
    local firstImgui = makeImgui({
        menuClicked = true,
        checkboxValues = {
            Enabled = true,
        },
    })
    self.h.rom.ImGui = firstImgui

    self.h:installFallbackRuntime(host)
    bridge.addMenuBar()
    bridge.renderWindow()

    local secondImgui, secondCalls = makeImgui()
    self.h.rom.ImGui = secondImgui
    bridge.renderWindow()

    lu.assertEquals(host.calls.setEnabled, { true })
    lu.assertEquals(secondCalls.checkboxCurrents, { true, false })
    lu.assertEquals(host.calls.drawTab, 2)
end

function TestFallbackUi:testFallbackRuntimeStagesDebugLocallyAfterToggle()
    local bridge = createBridge(self.h)
    local host = makeHost({
        modpack = "fallback-pack",
        debugMode = false,
        setDebugModeDoesNotMutate = true,
    })
    self.h.coordinator.register("fallback-pack", nil)
    local firstImgui = makeImgui({
        menuClicked = true,
        checkboxValues = {
            ["Debug Mode"] = true,
        },
    })
    self.h.rom.ImGui = firstImgui

    self.h:installFallbackRuntime(host)
    bridge.addMenuBar()
    bridge.renderWindow()

    local secondImgui, secondCalls = makeImgui()
    self.h.rom.ImGui = secondImgui
    bridge.renderWindow()

    lu.assertEquals(host.calls.setDebugMode, { true })
    lu.assertEquals(secondCalls.checkboxCurrents, { true, true })
end

function TestFallbackUi:testBridgeDispatchesReplacementRuntime()
    local bridge = createBridge(self.h)
    local firstHost = makeHost({ modpack = "fallback-pack", name = "First Fallback UI" })
    self.h.coordinator.register("fallback-pack", nil)
    self.h.rom.ImGui = makeImgui({ menuClicked = true })
    self.h:installFallbackRuntime(firstHost)
    bridge.addMenuBar()
    bridge.renderWindow()

    local secondHost = makeHost({ modpack = "fallback-pack", name = "Second Fallback UI" })
    self.h.rom.ImGui = makeImgui({ menuClicked = true })
    self.h:installFallbackRuntime(secondHost)
    bridge.addMenuBar()
    bridge.renderWindow()

    lu.assertEquals(firstHost.calls.drawTab, 1)
    lu.assertEquals(secondHost.calls.drawTab, 1)
end

function TestFallbackUi:testFallbackRuntimeReplacementClosesPreviousRuntime()
    local firstHost = makeHost({ modpack = "fallback-pack", name = "First Fallback UI" })
    self.h.coordinator.register("fallback-pack", nil)
    self.h.rom.ImGui = makeImgui({ menuClicked = true })
    local firstRuntime = self.h:installFallbackRuntime(firstHost)
    firstRuntime.addMenuBar()

    lu.assertEquals(self.h:countUiSuppressors(), 1)

    local secondHost = makeHost({ modpack = "fallback-pack", name = "Second Fallback UI" })
    self.h:installFallbackRuntime(secondHost)

    lu.assertEquals(self.h:countUiSuppressors(), 0)
end

function TestFallbackUi:testFallbackRuntimeRollbackRestoresPreviousRuntime()
    local firstHost = makeHost({ modpack = "fallback-pack", name = "First Fallback UI" })
    local secondHost = makeHost({ modpack = "fallback-pack", name = "Second Fallback UI" })
    self.h.coordinator.register("fallback-pack", nil)

    local firstRuntime = self.h:installFallbackRuntime(firstHost)
    local secondReceipt = self.h.fallbackUi.install(secondHost.getOwnerId(), secondHost)

    lu.assertTrue(secondReceipt.commit())
    lu.assertNotEquals(self.h:getFallbackUiRuntime(PLUGIN_GUID), firstRuntime)

    lu.assertTrue(secondReceipt.rollback())

    lu.assertEquals(self.h:getFallbackUiRuntime(PLUGIN_GUID), firstRuntime)
end

function TestFallbackUi:testFallbackRuntimeRetireLeavesSuccessorRuntimeInstalled()
    local firstHost = makeHost({ modpack = "fallback-pack", name = "First Fallback UI" })
    local secondHost = makeHost({ modpack = "fallback-pack", name = "Second Fallback UI" })
    self.h.coordinator.register("fallback-pack", nil)
    self.h.rom.ImGui = makeImgui({ menuClicked = true })
    local firstReceipt = self.h.fallbackUi.install(firstHost.getOwnerId(), firstHost)
    lu.assertTrue(firstReceipt.commit())
    local secondRuntime = self.h:installFallbackRuntime(secondHost)
    secondRuntime.addMenuBar()
    lu.assertEquals(self.h:countUiSuppressors(), 1)

    lu.assertTrue(firstReceipt.retire())

    lu.assertEquals(self.h:getFallbackUiRuntime(PLUGIN_GUID), secondRuntime)
    lu.assertEquals(self.h:countUiSuppressors(), 1)
end

function TestFallbackUi:testFallbackRuntimeRetireDoesNotRestorePreviousRuntime()
    local firstHost = makeHost({ modpack = "fallback-pack", name = "First Fallback UI" })
    local secondHost = makeHost({ modpack = "fallback-pack", name = "Second Fallback UI" })
    self.h.coordinator.register("fallback-pack", nil)

    self.h:installFallbackRuntime(firstHost)
    local secondReceipt = self.h.fallbackUi.install(secondHost.getOwnerId(), secondHost)
    lu.assertTrue(secondReceipt.commit())

    lu.assertTrue(secondReceipt.retire())

    lu.assertNil(self.h:getFallbackUiRuntime(PLUGIN_GUID))
end

function TestFallbackUi:testFallbackRuntimeIsRetiredWithOwningHost()
    local pluginGuid = "test-fallback-ui-retired-with-host"
    self.h.coordinator.register("fallback-pack", nil)

    local firstHost = self.h:createActivatedLibModule(pluginGuid, {
        id = "FallbackUiRuntimeRetire",
        name = "Fallback UI Runtime Retire",
        attachFallbackUi = true,
    })
    local firstRuntime = self.h:getFallbackUiRuntime(pluginGuid)
    local secondHost = self.h:createActivatedLibModule(pluginGuid, {
        id = "FallbackUiRuntimeRetire",
        name = "Fallback UI Runtime Retire",
        attachFallbackUi = true,
    })

    lu.assertNotEquals(firstHost, secondHost)
    lu.assertNotNil(self.h:getFallbackUiRuntime(pluginGuid))
    lu.assertNotEquals(self.h:getFallbackUiRuntime(pluginGuid), firstRuntime)
end

function TestFallbackUi:testCoordinatedFallbackShowsBreadcrumbWithoutOpeningWindow()
    local host = makeHost({ modpack = "fallback-pack" })
    self.h.coordinator.register("fallback-pack", "Fallback Pack", { ModEnabled = true })
    local imgui, calls = makeImgui({ menuClicked = true })
    self.h.rom.ImGui = imgui

    local runtime = self.h:installFallbackRuntime(host)
    runtime.addMenuBar()
    runtime.renderWindow()

    lu.assertEquals(calls.beginMenu, 0)
    lu.assertNil(calls.menuItem)
    lu.assertEquals(calls.textDisabled, { "Settings are in Fallback Pack Modpack Menu" })
    lu.assertEquals(calls.begin, 0)
end

function TestFallbackUi:testFallbackMarkerHidesWhenOnlyFallbackRuntimeIsCoordinated()
    local host = makeHost({ modpack = "fallback-pack" })
    self.h.coordinator.register("fallback-pack", "Test Pack", { ModEnabled = true })

    self.h:installFallbackRuntime(host)
    local row = self.h:getFallbackMarkerRow()

    lu.assertNotNil(row)
    lu.assertFalse(row.visible())
end

function TestFallbackUi:testFallbackMarkerShowsWhenFallbackRuntimeIsUncoordinated()
    local host = makeHost({ modpack = "fallback-pack" })
    self.h.coordinator.register("fallback-pack", nil)

    self.h:installFallbackRuntime(host)
    local row = self.h:getFallbackMarkerRow()

    lu.assertNotNil(row)
    local markerElement
    for _, element in pairs(self.h.rendererState.textElements) do
        if element.componentName == "AdamantOverlay_ModpackMark_FallbackUi_text" then
            markerElement = element
        end
    end
    lu.assertNotNil(markerElement)
    lu.assertEquals(markerElement.hudVisibility, "independent")
    lu.assertTrue(markerElement.isStamp)
    lu.assertTrue(row.visible())
    -- Drawn where the RunClear Modded stamp draws.
    lu.assertEquals(markerElement.layout.RightOffset, 24)
    lu.assertEquals(markerElement.layout.Y, 28)
end

function TestFallbackUi:testFallbackMarkerShowsWhenAnyFallbackRuntimeIsUncoordinated()
    local coordinatedHost = makeHost({ modpack = "fallback-pack" })
    local uncoordinatedHost = makeHost({ pluginGuid = "other-plugin", modpack = "other-pack" })
    self.h.coordinator.register("fallback-pack", "Test Pack", { ModEnabled = true })
    self.h.coordinator.register("other-pack", nil)

    self.h:installFallbackRuntime(coordinatedHost)
    self.h:installFallbackRuntime(uncoordinatedHost)
    local row = self.h:getFallbackMarkerRow()

    lu.assertNotNil(row)
    lu.assertTrue(row.visible())
end

function TestFallbackUi.testFallbackMarkerIsRedefinedAfterLibReload()
    local runtimeRoot = {}
    local first = createFallbackUiHarness({ runtime = runtimeRoot })
    local firstRow = first:getFallbackMarkerRow()
    lu.assertNotNil(firstRow)

    local second = createFallbackUiHarness({ runtime = runtimeRoot })
    local secondRow = second:getFallbackMarkerRow()

    lu.assertNotNil(secondRow)
    lu.assertNotIs(secondRow, firstRow)
end

function TestFallbackUi:testMenuTogglesWindowAndRenderDrawsControls()
    local host = makeHost({ modpack = "fallback-pack" })
    self.h.coordinator.register("fallback-pack", nil)
    local imgui, calls = makeImgui({
        menuClicked = true,
        buttonClicks = {
            ["Resync State"] = true,
        },
    })
    self.h.rom.ImGui = imgui

    local runtime = self.h:installFallbackRuntime(host)
    runtime.addMenuBar()
    runtime.renderWindow()

    lu.assertEquals(calls.beginMenu, 0)
    lu.assertEquals(calls.endMenu, 0)
    lu.assertEquals(calls.menuItem, "Show Mod Menu")
    lu.assertEquals(calls.setNextWindowSize, 1)
    lu.assertEquals(calls.title, "Fallback UI Test###FallbackUiTest")
    lu.assertEquals(calls.checkboxLabels, { "Enabled", "Debug Mode" })
    lu.assertEquals(host.calls.resync, 1)
    lu.assertEquals(host.calls.drawTab, 1)
    lu.assertEquals(host.calls.commitIfDirty, 1)
end

function TestFallbackUi:testFallbackWindowEndsImguiWindowWhenModuleDrawErrors()
    local host = makeHost({
        modpack = "fallback-pack",
        drawTabThrows = true,
    })
    self.h.coordinator.register("fallback-pack", nil)
    local imgui, calls = makeImgui({ menuClicked = true })
    self.h.rom.ImGui = imgui

    local runtime = self.h:installFallbackRuntime(host)
    runtime.addMenuBar()
    local ok, err = pcall(runtime.renderWindow)

    lu.assertFalse(ok)
    lu.assertStrContains(tostring(err), "draw tab boom")
    lu.assertEquals(calls.begin, 1)
    lu.assertEquals(calls.endWindow, 1)
    lu.assertEquals(calls.stylePopped, calls.stylePushed)
end

function TestFallbackUi:testFallbackWindowAppliesBalancedTheme()
    local host = makeHost({ modpack = nil })
    local imgui, calls = makeImgui({ menuClicked = true })
    self.h.rom.ImGui = imgui

    local runtime = self.h:installFallbackRuntime(host)
    runtime.addMenuBar()
    runtime.renderWindow()

    lu.assertEquals(calls.begin, 1)
    lu.assertTrue(calls.stylePushed > 0)
    lu.assertEquals(calls.stylePopped, calls.stylePushed)
end

function TestFallbackUi:testFallbackWindowPopsThemeWhenWindowIsCollapsed()
    local host = makeHost({ modpack = nil })
    local imgui, calls = makeImgui({ menuClicked = true, shouldDraw = false })
    self.h.rom.ImGui = imgui

    local runtime = self.h:installFallbackRuntime(host)
    runtime.addMenuBar()
    runtime.renderWindow()

    lu.assertTrue(calls.stylePushed > 0)
    lu.assertEquals(calls.stylePopped, calls.stylePushed)
end

function TestFallbackUi:testCloseFlushesRunDataAfterAffectingEnabledToggle()
    local setupCalls = 0
    self.h.game.setupRunData = function()
        setupCalls = setupCalls + 1
    end
    local host = makeHost({
        modpack = "fallback-pack",
        affectsRunData = true,
    })
    self.h.coordinator.register("fallback-pack", nil)
    local imgui = makeImgui({
        menuClicked = true,
        open = false,
        checkboxValues = {
            Enabled = false,
        },
    })
    self.h.rom.ImGui = imgui

    local runtime = self.h:installFallbackRuntime(host)
    runtime.addMenuBar()
    runtime.renderWindow()
    runtime.renderWindow()

    lu.assertEquals(host.calls.setEnabled, { false })
    lu.assertEquals(setupCalls, 1)
end

function TestFallbackUi:testDebugToggleDoesNotMarkRunDataDirty()
    local setupCalls = 0
    self.h.game.setupRunData = function()
        setupCalls = setupCalls + 1
    end
    local host = makeHost({
        modpack = "fallback-pack",
        affectsRunData = true,
    })
    self.h.coordinator.register("fallback-pack", nil)
    local imgui = makeImgui({
        menuClicked = true,
        open = false,
        checkboxValues = {
            ["Debug Mode"] = true,
        },
    })
    self.h.rom.ImGui = imgui

    local runtime = self.h:installFallbackRuntime(host)
    runtime.addMenuBar()
    runtime.renderWindow()

    lu.assertEquals(host.calls.setDebugMode, { true })
    lu.assertEquals(setupCalls, 0)
end

function TestFallbackUi:testFallbackWindowSuppressesOverlaysUntilClose()
    local host = makeHost({ modpack = "fallback-pack" })
    self.h.coordinator.register("fallback-pack", nil)
    local imgui = makeImgui({
        menuClicked = true,
        open = false,
    })
    self.h.rom.ImGui = imgui

    local runtime = self.h:installFallbackRuntime(host)
    runtime.addMenuBar()

    lu.assertEquals(self.h:countUiSuppressors(), 1)

    runtime.renderWindow()

    lu.assertEquals(self.h:countUiSuppressors(), 0)
end

function TestFallbackUi:testGuiClosedReleasesSuppressionWithoutClosingWindow()
    local host = makeHost({ modpack = "fallback-pack" })
    self.h.coordinator.register("fallback-pack", nil)
    local imgui = makeImgui({ menuClicked = true })
    self.h.rom.ImGui = imgui

    local runtime = self.h:installFallbackRuntime(host)
    runtime.addMenuBar()
    lu.assertEquals(self.h:countUiSuppressors(), 1)

    runtime.handleGuiClosed()
    lu.assertEquals(self.h:countUiSuppressors(), 0)

    runtime.renderWindow()

    lu.assertEquals(self.h:countUiSuppressors(), 1)
    lu.assertEquals(host.calls.drawTab, 1)
end

-- -----------------------------------------------------------------------------
-- Shared module frame
-- -----------------------------------------------------------------------------

local OPTIONS_TAB = "Module###module-" .. PLUGIN_GUID
-- These fallback hosts request no hotkeys, so the Lib tab reads just "Advanced".
local SETTINGS_TAB = "Advanced###advanced-" .. PLUGIN_GUID

function TestFallbackUi:testFrameDrawsEnabledAboveOptionsAndSettingsTabs()
    local host = makeHost({ modpack = "fallback-pack" })
    self.h.coordinator.register("fallback-pack", nil)
    local imgui, calls = makeImgui({ menuClicked = true, selectedTab = "module" })
    self.h.rom.ImGui = imgui

    local runtime = self.h:installFallbackRuntime(host)
    runtime.addMenuBar()
    runtime.renderWindow()

    lu.assertEquals(calls.order, {
        "checkbox:Enabled",
        "tabbar:##module-frame-" .. PLUGIN_GUID,
        "tab:" .. OPTIONS_TAB,
        "endtab",
        "tab:" .. SETTINGS_TAB,
        "endtabbar",
    })
    -- Options draws and commits the module tab; Settings content is not drawn while unselected.
    lu.assertEquals(host.calls.drawTab, 1)
    lu.assertEquals(host.calls.commitIfDirty, 1)
    lu.assertEquals(calls.buttons, {})
end

function TestFallbackUi:testSettingsTabDebugAndResyncAffectOnlyThisModule()
    local host = makeHost({ modpack = "fallback-pack", enabled = true })
    self.h.coordinator.register("fallback-pack", nil)
    local imgui, calls = makeImgui({
        menuClicked = true,
        selectedTab = "advanced",
        checkboxValues = {
            ["Debug Mode"] = true,
        },
        buttonClicks = {
            ["Resync State"] = true,
        },
    })
    self.h.rom.ImGui = imgui

    local runtime = self.h:installFallbackRuntime(host)
    runtime.addMenuBar()
    runtime.renderWindow()

    lu.assertEquals(calls.checkboxLabels, { "Enabled", "Debug Mode" })
    lu.assertEquals(calls.tabs, { OPTIONS_TAB, SETTINGS_TAB })
    -- Debug Mode writes through the module's setDebugMode; Resync resyncs this module.
    lu.assertEquals(host.calls.setDebugMode, { true })
    lu.assertEquals(host.calls.resync, 1)
    lu.assertEquals(host.calls.setEnabled, {})
    lu.assertEquals(host.calls.drawTab, 0)
end

-- A disabled module is just its switch: no tabs, so no Debug Mode, Resync or hotkey rows.
function TestFallbackUi:testDisabledModuleDrawsOnlyTheEnabledSwitch()
    local host = makeHost({ modpack = "fallback-pack", enabled = false })
    self.h.coordinator.register("fallback-pack", nil)
    local imgui, calls = makeImgui({
        menuClicked = true,
        selectedTab = "advanced",
        checkboxValues = { ["Debug Mode"] = true },
        buttonClicks = { ["Resync State"] = true },
    })
    self.h.rom.ImGui = imgui

    local runtime = self.h:installFallbackRuntime(host)
    runtime.addMenuBar()
    runtime.renderWindow()

    lu.assertEquals(calls.checkboxLabels, { "Enabled" })
    lu.assertEquals(calls.tabs, {})
    lu.assertEquals(host.calls.setDebugMode, {})
    lu.assertEquals(host.calls.resync, 0)
    lu.assertEquals(host.calls.drawTab, 0)
end
