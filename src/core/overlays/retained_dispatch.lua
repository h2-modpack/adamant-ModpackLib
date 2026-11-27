local deps = ...

local getRegistry = deps.getRegistry
local renderer = deps.renderer
local segments = deps.segments

local function clearTable(tableValue)
    for key in pairs(tableValue) do
        tableValue[key] = nil
    end
end

local function appendSlotHandles(slot, handles)
    if slot.kind == "line" then
        handles[#handles + 1] = slot.handle
    elseif slot.kind == "table" or slot.kind == "rows" then
        for _, handle in ipairs(slot.handles) do
            handles[#handles + 1] = handle
        end
    end
end

local function refreshHandle(handle)
    handle.refreshOwned()
end

local function refreshSlot(slot)
    if slot.kind == "line" then
        refreshHandle(slot.handle)
    elseif slot.kind == "table" or slot.kind == "rows" then
        renderer.refreshOwnedStackRowHandles(slot.handles)
    end
end

local function refreshRegistry(registry)
    local handles = {}
    for _, slot in pairs(registry.elements) do
        appendSlotHandles(slot, handles)
    end
    renderer.refreshOwnedStackRowHandles(handles)
end

local function createOverlayProjection(registry)
    local overlay = {}

    function overlay.setLine(name, valuesTable)
        local slot = registry.elements[name]
        if slot and slot.kind == "line" then
            slot.values = valuesTable
            return true
        end
        return false
    end

    function overlay.setTable(name, rows)
        local slot = registry.elements[name]
        if not (slot and slot.kind == "table") then
            return false
        end
        clearTable(slot.rows)
        clearTable(slot.rowIndexByKey)
        for index, row in ipairs(rows or {}) do
            if index > #slot.handles then
                break
            end
            slot.rows[index] = row
            if type(row) == "table" and row.key ~= nil then
                slot.rowIndexByKey[row.key] = index
            end
        end
        return true
    end

    function overlay.setRows(name, rows)
        local slot = registry.elements[name]
        if not (slot and slot.kind == "rows") then
            return false
        end
        clearTable(slot.rows)
        local normalized = segments.normalizeRows("overlay.setRows('" .. tostring(name) .. "')",
            slot.spec.region, rows, #slot.handles)
        for index, row in ipairs(normalized) do
            slot.rows[index] = row
        end
        return true
    end

    function overlay.setCell(tableName, rowKey, columnKey, value)
        local slot = registry.elements[tableName]
        if not (slot and slot.kind == "table") then
            return false
        end
        local rowIndex = slot.rowIndexByKey[rowKey]
        local row = rowIndex and slot.rows[rowIndex] or nil
        if type(row) ~= "table" then
            return false
        end
        row[columnKey] = value
        return true
    end

    function overlay.refresh(name)
        local slot = registry.elements[name]
        if not slot then
            return false
        end
        refreshSlot(slot)
        return true
    end

    function overlay.refreshOwned()
        refreshRegistry(registry)
        return true
    end

    if registry.explicitOwner == true then
        function overlay.refreshRegion(region)
            renderer.refreshStackRows(region)
        end

        function overlay.refreshAll()
            renderer.refreshStackRows()
            renderer.refreshTextElements(true)
        end
    end

    return overlay
end

local function dispatchProjection(registry, callback, event)
    local overlay = createOverlayProjection(registry)
    if registry.explicitOwner == true then
        callback(overlay, event)
        return
    end
    callback(registry.host, registry.runtime, overlay, event)
end

-- `opts.when` was validated when the interval was declared.
local function shouldDispatchInterval(registry, event)
    local when = event.opts.when
    if when == nil then
        return true
    end
    local intervalEvent = {
        name = event.name,
        now = event.now,
    }
    if registry.explicitOwner == true then
        return when(intervalEvent) == true
    end
    return when(registry.host, registry.runtime, intervalEvent) == true
end

local function dispatchCommit(owner, commit)
    local registry = getRegistry(owner, false)
    if not registry then
        return
    end
    if registry.hidden == true then
        return
    end

    for _, callback in ipairs(registry.events.commit) do
        dispatchProjection(registry, callback, commit)
    end
end

local function dispatchIntervals(now)
    now = tonumber(now) or os.clock()
    local function dispatchRegistry(registry)
        if registry.hidden == true then
            return
        end
        for _, event in pairs(registry.events.intervals) do
            event.now = now
            local shouldRun = shouldDispatchInterval(registry, event)
            if shouldRun and (event.lastRun == nil or now - event.lastRun >= event.seconds) then
                event.lastRun = now
                dispatchProjection(registry, event.callback, {
                    name = event.name,
                    now = now,
                })
            end
        end
    end

    for _, registry in pairs(deps.state.explicitRegistries) do
        dispatchRegistry(registry)
    end
    for _, registry in pairs(deps.state.tableRegistries) do
        if registry.explicitOwner ~= true then
            dispatchRegistry(registry)
        end
    end
end

local function dispatchAfterHook(owner, path, args, results)
    local registry = getRegistry(owner, false)
    local event = registry and registry.events.afterHooks[path] or nil
    if not event then
        return
    end
    if registry.hidden == true then
        return
    end

    dispatchProjection(registry, event.callback, {
        path = path,
        args = args or {},
        result = results and results[1] or nil,
        results = results or {},
    })
end

return {
    dispatchCommit = dispatchCommit,
    dispatchIntervals = dispatchIntervals,
    dispatchAfterHook = dispatchAfterHook,
}
