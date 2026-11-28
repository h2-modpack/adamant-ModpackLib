# Overlays

Overlays are retained HUD projections owned by a managed module. They are useful for gameplay-facing status text, counters, timers, or compact tables that should appear in Lib-managed HUD regions.

Use overlays when the module needs a retained display. Use widgets when the module needs configuration UI.

## Normal Shape

Create the module, declare overlays on `module.overlays`, then activate:

```lua
local module, err = lib.createModule({
    pluginGuid = PLUGIN_GUID,
    config = config,
    id = MODULE_ID,
    name = "Example Module",
})
if not module then return end

module.data.define(data.buildStorage())
module.ui.tab(ui.drawTab)

module.overlays.createLine("summary.igt", {
    region = "middleRightStack",
    order = module.overlays.order.module,
    columnGap = 20,
    columns = {
        { key = "label", minWidth = 40 },
        { key = "time", minWidth = 80 },
    },
})

module.overlays.onCommit(function(host, runtime, overlay)
    overlay.setLine("summary.igt", {
        label = "IGT:",
        time = runtime.data.read("TimerText") or "00:00.00",
    })
    overlay.refresh("summary.igt")
end)

module.activate()
```

`module.overlays` is bound to the module, so overlay declarations do not need
a separate owner argument or a construction-time callback.

Declarations are validated when called. An unknown `region`, malformed
`columns`, `maxRows` or `segmentGap`, a non-positive `onInterval` period, or bad
`onInterval` opts fails that call with `overlays.invalid_registration`, not
`module.activate()`.

## Retained Elements

Use:

- `module.overlays.createLine(name, spec)`
- `module.overlays.createTable(name, spec)`
- `module.overlays.createRows(name, spec)`

Retained element names are local to the module owner id derived from
`pluginGuid`. Different modules can reuse the same local element names without
colliding.

The shared managed regions exposed to modules (also listed as
`module.overlays.regions`) are:

- `middleRightStack`: right-anchored status stack shown during normal play
- `centerLowerStack`: centered stack in the lower half of the screen
- `victoryStack`: rows beneath the `Modded` label on the victory (RunClear)
  screen. Elements here are HUD-independent regardless of `hudVisibility` and
  are shown only while RunClear is open, the label is eligible, no
  configuration-window suppression is active, and the element's own `visible`
  passes

Fonts: overlay text defaults to `module.overlays.fonts.label`
(`P22UndergroundSCMedium`, the game HUD font). Use
`module.overlays.fonts.numeric` in a `textArgs.Font` for digit columns that
should align (timers, counters). Any other game font name can still be set
directly through `textArgs.Font`.

Order bands:

- `module.overlays.order.system`
- `module.overlays.order.modpack`
- `module.overlays.order.module`
- `module.overlays.order.debug`

## Segment Rows

Use `createRows` when a row mixes text and inline icons. Each row is an ordered
list of segments; each segment gets its own HUD text box.

```lua
module.overlays.createRows("guide", {
    region = "middleRightStack",
    maxRows = 4,
    segmentGap = 4,
})

module.overlays.onCommit(function(host, runtime, overlay)
    overlay.setRows("guide", {
        { segments = {
            { text = "Choose #23" },
            { icon = "ExampleMod_Boon", scale = 0.5, width = 24 }, -- a name registered on Icons
            { icon = "ExampleMod_Gold", scale = 0.5, width = 40, suffix = "x2" },
        } },
    })
    overlay.refresh("guide")
end)
```

- A text segment is `{ text = "...", width = px }`. An icon segment is
  `{ icon = "<Icons name>", scale = n, width = px, suffix = "..." }`: Lib draws
  `{!Icons.<icon>}` then `suffix` in a text box created with
  `TextSymbolScale = scale`. The name must be an identifier on the game's
  `Icons` table; drawn size is the icon frame size times `scale`.
- In right-anchored regions the last segment sits at the edge and each earlier
  one is placed by the widths after it plus `segmentGap`. Every segment but the
  first needs a `width`; the first is right-justified against its neighbour.
  Centered regions need a `width` on every segment.
- Text changes update a box in place; a changed position or `scale` recreates
  only that segment. Segments a row no longer has are hidden.
- An invalid row warns with `overlays.invalid_rows` and renders blank.

## Projection Events

Overlay projections can update retained elements from:

- `module.overlays.onCommit(function(host, runtime, overlay, commit) ... end)`
- `module.overlays.onInterval(name, seconds, function(host, runtime, overlay, event) ... end, opts)`
- `module.overlays.afterHook(path, function(host, runtime, overlay, event) ... end)`

`host` is the normal callback-safe module utility object. `runtime` is the runtime
callback object, so read committed module data through `runtime.data`.

The retained overlay projection exposes:

- `overlay.setLine(name, values)`
- `overlay.setTable(name, rows)`
- `overlay.setCell(tableName, rowKey, columnKey, value)`
- `overlay.setRows(name, rows)`
- `overlay.refresh(name)`
- `overlay.refreshOwned()`

`overlay.refresh(name)` refreshes one retained element owned by the module.
`overlay.refreshOwned()` refreshes every retained element owned by the module.
Modules should call one of these after changing retained values or when their
own overlay visibility predicates may have changed. The owned refresh path does
not re-evaluate sibling modules' visibility during layout; each module owns
keeping its own retained projection fresh.

Do not capture UI state in overlay callbacks.
Projection callbacks are runtime projections, not draw callbacks. They do not
receive `draw`, `state`, or `actions`, and should not cache their
`runtime` or `overlay` objects outside the callback.

## Visibility And UI Suppression

Overlay visibility has multiple gates:

- Lib follows game-HUD visibility by default (`hudVisibility = "follow"`).
- A line, table or rows element may opt into `hudVisibility = "independent"` to remain visible
  while the combat HUD is hidden. This does not bypass the gates below.
- Each overlay can provide its own `visible` boolean or callback.
- Lib modpack and fallback configuration UI suppress the entire overlay layer while open.
- Lib's developer hotkey `Ctrl+Alt+F10` hides the entire overlay layer until pressed again or the
  game restarts.

Module code does not call suppression APIs directly. Lib modpack and fallback UI
windows acquire and release suppression through their runtime facades while
foreground configuration UI is open.

Independent overlays use the same retained components, projection callbacks,
ordering, and cleanup as ordinary overlays. HUD hiding preserves stack positions;
it does not compact independent rows into the space of hidden HUD-following rows.
Independence does not guarantee drawing above fullscreen menus or loading screens,
or rendering when the native HUD component host does not exist.

## Common Mistakes

- Do not render overlay text directly from draw-tab UI code.
- Do not use overlays for editable configuration.
- Do not read staged UI state values from projection callbacks.
- Do not call draw widgets or raw ImGui from overlay projection callbacks.

See also:
- [MANAGED_STATE.md](MANAGED_STATE.md)
- [WIDGETS.md](WIDGETS.md)
- [../../../API.md](../../../API.md)
