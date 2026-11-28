local deps = ...
local overlaySurface = deps.overlaySurface
local packRegistry = deps.packRegistry
local hashCodec = deps.hashCodec
local fingerprint = deps.fingerprint
local createTheme = deps.createTheme

-- Never occurs inside a canonical hash or an escaped pack id: every `|` there is a single
-- separator followed by an escaped, non-empty key.
local PACK_SEPARATOR = "||"

local function collectContributions()
    local contributions = {}
    for _, packId in ipairs(packRegistry.packList) do
        local pack = packRegistry.packs[packId]
        local hud = pack and pack.hud
        local contribution = hud and type(hud.getMarkerContribution) == "function"
            and hud.getMarkerContribution() or nil
        if contribution then
            contributions[#contributions + 1] = contribution
        end
    end
    table.sort(contributions, function(a, b)
        return a.packId < b.packId
    end)
    return contributions
end

--- Combines pack contributions into the marker text and whether every contributor hides it.
local function combine(contributions)
    if #contributions == 0 then
        return "", true
    end
    local hidden = true
    for _, contribution in ipairs(contributions) do
        if contribution.hideHashMarker ~= true then
            hidden = false
        end
    end
    if #contributions == 1 then
        return contributions[1].fingerprint, hidden
    end
    local parts = {}
    for index, contribution in ipairs(contributions) do
        parts[index] = hashCodec.escapeToken(contribution.packId) .. "=" .. contribution.canonical
    end
    return fingerprint(table.concat(parts, PACK_SEPARATOR)), hidden
end

--- The one library-owned HUD marker carrying the fingerprint of every enabled pack.
local function createCombinedMarker()
    local text = ""
    local hidden = true
    local defined = false
    local markerContext = nil

    local function project(ctx)
        ctx.setLine("hash", text)
        ctx.setLine("victoryHash", text)
        ctx.refreshOwned()
    end

    local function visible()
        return text ~= "" and not hidden
    end

    local function define()
        local theme = createTheme()
        local order = overlaySurface.order.system + 1
        overlaySurface.define("hash", function(overlays)
            -- Directly under the Modded marker in play, and under the Modded label on RunClear.
            overlays.createStamp("hash", {
                hudVisibility = "independent",
                componentName = "ModpackMark_Hash",
                region = "topRightStack",
                order = order,
                visible = visible,
                minWidth = 120,
                textArgs = { Color = theme.colors.text },
            })
            overlays.createLine("victoryHash", {
                componentName = "ModpackMark_VictoryHash",
                region = "victoryStack",
                order = order,
                visible = visible,
                minWidth = 120,
                textArgs = { Color = theme.colors.text },
            })
            overlays.onCommit(function(ctx)
                markerContext = ctx
                project(ctx)
            end)
        end)
    end

    local function refresh()
        text, hidden = combine(collectContributions())
        if not defined then
            defined = true
            define()
            return
        end
        if markerContext then
            project(markerContext)
        end
    end

    return {
        refresh = refresh,
    }
end

return createCombinedMarker
