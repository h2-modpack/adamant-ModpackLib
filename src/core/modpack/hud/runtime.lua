--- Create the HUD subsystem for one coordinator pack: its contribution to the combined marker.
--- @param packId string Pack identifier the combined fingerprint orders and prefixes by.
--- @param configHash table Config-hash subsystem returned by `createConfigHash(...)`.
--- @param config table Coordinator config table containing `ModEnabled`.
--- @param hideHashMarker boolean|nil Whether this pack asks to hide the combined marker.
--- @param combinedMarker table Library-owned combined marker returned by `combined_marker.lua`.
--- @return table hud HUD object exposing marker/hash update helpers.
local function createHud(packId, configHash, config, hideHashMarker, combinedMarker)
    local currentCanonical = nil
    local currentFingerprint = nil
    local hashDirty = false

    local function captureHash()
        currentCanonical, currentFingerprint = configHash.GetConfigHash()
        hashDirty = false
    end

    local function getMarkerContribution()
        if config.ModEnabled ~= true or currentFingerprint == nil then
            return nil
        end
        return {
            packId = packId,
            canonical = currentCanonical,
            fingerprint = currentFingerprint,
            hideHashMarker = hideHashMarker == true,
        }
    end

    local function updateHash()
        captureHash()
        combinedMarker.refresh()
    end

    local function markHashDirty()
        hashDirty = true
    end

    local function flushPendingHash()
        if hashDirty and config.ModEnabled then
            updateHash()
        end
    end

    local function setModMarker(enabled)
        if enabled then
            captureHash()
        else
            currentCanonical = nil
            currentFingerprint = nil
            hashDirty = false
        end
        combinedMarker.refresh()
    end

    return {
        getMarkerContribution = getMarkerContribution,
        setModMarker    = setModMarker,
        markHashDirty   = markHashDirty,
        flushPendingHash = flushPendingHash,
        updateHash      = updateHash,
        getConfigHash   = configHash.GetConfigHash,
        applyConfigHash = configHash.ApplyConfigHash,
    }
end

return createHud
