local deps = ...

-- Validates authored segment-row data at `overlay.setRows` and normalizes each segment into the
-- text its HUD component displays. An invalid row warns and renders blank.
local logging = deps.logging
local regions = deps.regions

local segments = {}

local DEFAULT_REGION = "middleRightStack"

local function isPositiveNumber(value)
    return type(value) == "number" and value > 0
end

local function isFiniteNumber(value)
    return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function isIdentifier(value)
    return type(value) == "string" and value:match("^[%a_][%w_]*$") ~= nil
end

-- Returns the normalized segment, or nil and the reason it is invalid.
local function normalizeSegment(segment, index, widthRequired)
    if type(segment) ~= "table" then
        return nil, "must be a table"
    end
    if segment.width ~= nil and not isPositiveNumber(segment.width) then
        return nil, "width must be a positive number"
    end
    if segment.width == nil and widthRequired then
        return nil, index == 1 and "width is required in a centered region" or "width is required after the first segment"
    end
    if segment.icon ~= nil then
        if segment.text ~= nil then
            return nil, "must set either text or icon, not both"
        end
        if not isIdentifier(segment.icon) then
            return nil, "icon must be an identifier"
        end
        if segment.scale ~= nil and not isPositiveNumber(segment.scale) then
            return nil, "scale must be a positive number"
        end
        if segment.suffix ~= nil and type(segment.suffix) ~= "string" then
            return nil, "suffix must be a string"
        end
        if segment.offset ~= nil and not isFiniteNumber(segment.offset) then
            return nil, "offset must be a finite number"
        end
        return {
            text = "{!Icons." .. segment.icon .. "}" .. (segment.suffix or ""),
            width = segment.width,
            scale = segment.scale,
            offset = segment.offset,
        }
    end
    if type(segment.text) ~= "string" and type(segment.text) ~= "number" then
        return nil, "must set text (a string) or icon"
    end
    return {
        text = tostring(segment.text),
        width = segment.width,
    }
end

-- Returns one authored row's (`{ segments = { ... } }`) normalized segments, or an empty list
-- after a warning when the row is invalid.
local function normalizeRow(context, regionName, rowIndex, row)
    local region = regions[regionName or DEFAULT_REGION]
    local centered = region ~= nil and region.anchor == "center"
    if type(row) ~= "table" or (row.segments ~= nil and type(row.segments) ~= "table") then
        logging.violate("overlays.invalid_rows", "%s: row #%d must be a table with a segments array", context, rowIndex)
        return {}
    end
    local normalized = {}
    for index, segment in ipairs(row.segments or {}) do
        local value, reason = normalizeSegment(segment, index, centered or index > 1)
        if not value then
            logging.violate("overlays.invalid_rows", "%s: row #%d segment #%d %s", context, rowIndex, index, reason)
            return {}
        end
        normalized[index] = value
    end
    return normalized
end

--- Normalizes the authored rows for a rows element in `regionName`, keeping the first `maxRows`.
--- Returns one normalized segment list per row; non-array `rows` warns and yields no rows.
function segments.normalizeRows(context, regionName, rows, maxRows)
    local normalized = {}
    if rows ~= nil and type(rows) ~= "table" then
        logging.violate("overlays.invalid_rows", "%s: rows must be an array", context)
        return normalized
    end
    for index, row in ipairs(rows or {}) do
        if index > maxRows then
            break
        end
        normalized[index] = normalizeRow(context, regionName, index, row)
    end
    return normalized
end

return segments
