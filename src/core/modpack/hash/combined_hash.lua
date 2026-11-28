local deps = ...
local hashCodec = deps.hashCodec
local fingerprint = deps.fingerprint

-- Never occurs inside a canonical hash or an escaped pack id: every `|` there is a single
-- separator followed by an escaped, non-empty key.
local PACK_SEPARATOR = "||"

local function collectContributions(packRegistry)
    local contributions = {}
    for _, packId in ipairs(packRegistry.packList or {}) do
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

--- The combined fingerprint of every enabled pack, or "" when no pack contributes or every
--- contributor sets `hideHashMarker`. One contributor shows its own fingerprint.
local function readCombinedHash(packRegistry)
    local contributions = collectContributions(packRegistry)
    local shown = false
    for _, contribution in ipairs(contributions) do
        if contribution.hideHashMarker ~= true then
            shown = true
        end
    end
    if not shown then
        return ""
    end
    if #contributions == 1 then
        return contributions[1].fingerprint
    end
    local parts = {}
    for index, contribution in ipairs(contributions) do
        parts[index] = hashCodec.escapeToken(contribution.packId) .. "=" .. contribution.canonical
    end
    return fingerprint(table.concat(parts, PACK_SEPARATOR))
end

return readCombinedHash
