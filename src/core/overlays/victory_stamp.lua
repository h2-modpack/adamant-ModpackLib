local deps = ...

-- The victory (RunClear) label repeating the in-play stamp's text while a stamp overlay is eligible.
local overlayGameDeps = deps.gameDeps
local values = deps.values
local hudComponents = deps.hudComponents
local stampLayout = deps.stampLayout
local rendererState = deps.state

local victoryStamp = {}

function victoryStamp.isScreenOpen()
    local screens = overlayGameDeps.ActiveScreens()
    return screens ~= nil and screens.RunClear ~= nil
end

--- Creates or removes the stamp to match `eligible`, showing `text`.
---@param eligible boolean
---@param text string|nil The eligible stamp's text.
---@return boolean changed True when the stamp was created or removed.
function victoryStamp.sync(eligible, text)
    local entry = rendererState.victoryStamp
    if not eligible then
        if not entry then
            return false
        end
        hudComponents.discard(entry)
        local data = overlayGameDeps.ScreenData()
        if data and data.HUD and data.HUD.ComponentData then
            data.HUD.ComponentData[entry.componentName] = nil
        end
        rendererState.victoryStamp = nil
        return true
    end

    local created = entry == nil
    if created then
        entry = {
            componentName = "AdamantVictoryStamp",
            layout = values.deepCopy(stampLayout),
            textArgs = {},
        }
        rendererState.victoryStamp = entry
    end
    text = text or ""
    local previousId = entry.componentId
    local component = hudComponents.ensure(entry)
    if component and previousId ~= component.Id then
        overlayGameDeps.ModifyTextBox({ Id = component.Id, Text = text })
        overlayGameDeps.SetAlpha({ Id = component.Id, Fraction = 1.0, Duration = 0.0 })
        entry.text = text
    elseif component and entry.text ~= text then
        overlayGameDeps.ModifyTextBox({ Id = component.Id, Text = text })
        entry.text = text
    end
    return created
end

return victoryStamp
