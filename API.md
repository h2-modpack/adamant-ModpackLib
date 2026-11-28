# adamant-ModpackLib API

This is the public Lib surface.

Preferred usage uses top-level module authoring helpers plus namespaces for specialized APIs:
- `lib.createModule(...)`
- `lib.modpack.*`
- `module.fallbackUi.*`
- `module.hooks.*`
- `module.controls.*`
- `module.hotkeys.*`
- `module.overlays.*`
- `module.shared.*`
- `module.mutation.*`

Coordinator-owned discovery, hash/profile, HUD, and shared pack UI behavior are
available from `lib.modpack`.

## Core Model

Modules create a declaration object through `lib.createModule(...)`, declare
data/UI/runtime capabilities on that object, then call `module.activate()`.

`createModule(...)` accepts only module identity, display metadata, `config`,
and optional `modpack`. Everything else is declared through namespaces before
activation:
- `module.data.define(...)`
- `module.status.define(...)`
- `module.actions.define(...)`
- `module.cache.define(...)`
- `module.controls.defineTemplates(...)`
- `module.controls.define(...)`
- `module.hotkeys.request(...)`
- `module.ui.tab(...)` or `module.ui.tabs(...)`
- `module.ui.header(...)`
- `module.ui.quickContent(...)`
- `module.onCommit(...)`
- `module.hooks.*`
- `module.shared.*`
- `module.mutation.*`
- `module.overlays.*`
- `module.fallbackUi.*`

That module owns:
- its tab draw callbacks (`ui.tab` or `ui.tabs`)
- optional header and `drawQuickContent` callbacks
- built-in module registry helpers for Lib modpack and fallback UI

Module behavior is hosted through Lib's live module registry.

## `module.ui`

Declare exactly one of `tab` or `tabs` before `module.activate()`; combining
them, or declaring neither, fails at declaration/activation with
`module.invalid_create_opts`.

- `module.ui.tab(fn)`: one content tab labelled `Module`.
- `module.ui.tabs({ { id, label, draw, state? }, ... })`: several top-level
  tabs in declaration order. `id` is a stable identifier unique in the module,
  `label` a non-empty string, `draw(host, ui)` draws the tab while it is
  active. Optional `state(host, ui)` returns `"attention"`, `"muted"`, or nil
  and colours the tab label; any other value raises `module.invalid_tab_state`.
  The list is validated when declared.
- `module.ui.header(fn)`: optional `(host, ui)` callback drawn between Enabled
  and the tab bar while the module is enabled.
- `module.ui.quickContent(fn)`: optional Quick Setup content.

Lib hosts every module in one shared frame, in the modpack window module page
and the standalone fallback window alike:

```text
[x] Enabled
(header, when declared)
[ Module | Hotkeys & Advanced ]               -- ui.tab
[ <tab> | <tab> | ... | Hotkeys & Advanced ]  -- ui.tabs
```

A disabled module draws only Enabled. The header and the active tab commit
once per frame. The last tab is Lib's: `Hotkeys & Advanced` (`Advanced` for a
module without hotkey requests, `(!)` suffix while a hotkey is conflict,
reserved, or invalid) with the module's hotkey rows, **All hotkeys...**, Debug
Mode, and Resync State for this module. Vertical navigation inside a tab
(`draw.nav.verticalTabs`) is fine; a top-level horizontal tab bar should be
`ui.tabs` instead.

## `lib.modpack`

Coordinator-facing pack orchestration. Use this from coordinator packages, not
from ordinary module code.

```lua
local lib = rom.mods["adamant-ModpackLib"]
local Modpack = lib.modpack

Modpack.registerCoordinator(PACK_ID, "My Modpack", config, rebuildModpack)

local ok = Modpack.createPack(PACK_ID, config, #config.Profiles, defaultProfiles, {
    moduleOrder = {
        "ExampleModule",
    },
    drawPackQuickContent = drawPackQuickContent,
})

local callbacks = Modpack.createGuiCallbacks(PACK_ID)
rom.gui.add_imgui(callbacks.render)
rom.gui.add_always_draw_imgui(callbacks.alwaysDraw)
rom.gui.add_to_menu_bar(callbacks.menuBar)
```

Surface:

- `lib.modpack.registerCoordinator(packId, displayName, config, rebuildCallback?)`
- `lib.modpack.createPack(packId, config, numProfiles, defaultProfiles, opts?)`
- `lib.modpack.createGuiCallbacks(packId)`

`config` must contain `ModEnabled`, `DebugMode`, and `Profiles` for
`createPack(...)`. `registerCoordinator(...)` only needs `ModEnabled` because it
also supports clearing registration with `nil` config.

`opts` supports:

- `moduleOrder`: ordered module ids pinned first in the sidebar
- `drawPackQuickContent(ctx)`: coordinator-owned Quick Setup renderer
- `hideHashMarker`: asks Lib to leave the combined hash off the HUD `Modded`
  marker without disabling the pack UI. The hash covers every enabled pack and
  is left off only when every contributing pack sets this; a pack that sets it
  still contributes to the hash

`createPack(...)` returns `ok, pack, err`. It logs construction failures and
returns `false, nil, err` instead of throwing to the coordinator.

For the coordinator contract, Quick Setup, and hash/profile ABI, use
[docs/modpack-authors/README.md](docs/modpack-authors/README.md).

## `module.controls`

Composite controls bundle private Lib-managed storage, runtime readers, and draw
renderers. They are for repeated UI/data concepts that are larger than one
widget but smaller than a module.

```lua
module.controls.defineTemplates({
    RangeSelector = RangeSelectorTemplate,
})

module.controls.define({
    Priority = {
        template = "RangeSelector",
        label = "Priority",
    },
})
```

Runtime code uses:

```lua
local priority = runtime.controls.read("Priority")
```

Draw code uses:

```lua
ui.draw.control(ui.controls.get("Priority"), "compact")
```

Control storage is private. Normal `ui.data` and `runtime.data` cannot access
generated control aliases.

## `module.hotkeys`

Lib-owned hotkeys: a module requests a key for an event; Lib owns the binding,
resolves which request owns each key, dispatches presses, and reports a status.
Guide: [docs/module-authors/capabilities/HOTKEYS.md](docs/module-authors/capabilities/HOTKEYS.md).

### `module.hotkeys.request(id, opts)`

Declare before `module.activate()`.

- `id`: stable identifier, unique in the module.
- `opts.label`: non-empty string.
- `opts.onPress(host, runtime)`: runs on the runtime lane when this request
  owns its key, the module is enabled, and the Hell2Modding overlay is closed.
  Errors are reported once per request until the binding changes.
- `opts.default?`: `""` (default, unbound) or `[Ctrl+][Shift+][Alt+]F1`-`F12`.
- `opts.alias?`: storage alias for the binding, default `"Hotkey_<id>"`. Lib
  declares it as a persisted `string` data root with `hash = false`; the module
  must not declare it in `module.data.define`.
- `opts.tooltip?`: string.

### Lib-drawn hotkey UI

Authors only declare requests; Lib draws the controls. The module frame's
**Hotkeys & Advanced** tab shows one row per request with the label, modifier
and key dropdowns, and the short status (`text`, with `detail` as tooltip),
plus **All hotkeys...**, which opens Lib's window on its Hotkeys tab. Edits
commit through the module like any staged edit. There is no author hotkey
widget (`draw.widgets.hotkey` and `ui.hotkeys.get` do not exist).

### `ui.hotkeys.status(id)` / `runtime.hotkeys.status(id)`

`status(id)` returns `{ state, binding, owner?, reason?, text, detail? }` with
`state` one of `"active"`, `"conflict"`, `"reserved"`, `"unbound"`,
`"invalid"`, `"disabled"`; `owner = { moduleName, label }` on conflicts and
`reason` (`"Lib: hide all overlays"`, `"Hell2Modding overlay"` or
`"Lib settings"`) on reserved keys.
`text` is the short inline status (`"Active"`, `"In use by Quick Pause"`, ...);
`detail` is the tooltip sentence, nil when `text` says it all. Unknown ids
raise `hotkeys.unknown_request`.

### Reserved keys

Lib's own `Ctrl+Alt+F10` (hide all overlays), the Hell2Modding overlay key
(`gui_toggle` in `Hell2Modding-Hell2Modding-Hotkeys.cfg`, ReturnOfModding config
folder) and the comma-separated Lib config list `ReservedHotkeys` never dispatch
to a module. A bare key
reserves every modifier combination; an entry with modifiers reserves exactly
that binding. Lib's window (`adamant-lib` menu > **Settings**, always shown)
has a **Hotkeys** tab listing every request across every pack and standalone
module (conflicts first, disabled last) and is the only editor for the
reserved list.

## `module.shared`

Small registry for optional cross-module cooperation. Shared has two surfaces:
event signals and owner-published read models. Both are declared after
`lib.createModule(...)` returns and before `module.activate()`.

Typical listener declaration before activation:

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

module.shared.listen("run-director.route-state", "routeChanged", function(host, runtime, payload)
    host.log("route changed: %s", tostring(payload.route))
end)

module.shared.data.owner("GodAvailability", {
    id = "run-director.god-availability",
    default = {
        active = false,
        available = {},
    },
})

module.activate()
```

Runtime emitter:

```lua
runtime.shared.emit("run-director.route-state", "routeChanged", {
    route = "Apollo",
})
```

Draw callbacks queue shared emits through the draw shared surface:

```lua
ui.shared.emit("run-director.route-state", "routeChanged", {
    route = ui.data.read("Route"),
})
```

Surface:
- `module.shared.data.owner(name, { id = string, default? = value })`
- `module.shared.data.reader(name, { id = string, fallback? = value })`
- `module.shared.listen(id, eventName, callback)`
- `runtime.shared.emit(id, eventName, payload)` outside draw callbacks; returns `true, deliveredCount`
- `ui.shared.emit(id, eventName, payload)` from draw callbacks; returns `true` after staging, with delivery during commit

Rules:
- Shared ids should describe domain behavior, not consumer names
- shared data declarations do not participate in the module structural fingerprint
- shared data writes go through `runtime.shared.*` or `ui.shared.*`
- shared data reads return fallback when no active publisher exists
- absence means the optional notification has no listeners
- events are runtime notifications; listener order is unspecified and nested emits are queued
- listener callbacks receive `host`, `runtime`, and `payload`
- disabled listener hosts do not receive events
- disabled emitter hosts do not emit events
- one failing listener logs and does not stop remaining listeners
- events are not replayed to late listeners
- event payloads should be small signals, not durable shared state

Use shared data for synchronous read-sharing and shared events for
notifications and coordination signals.

Shared data owner:

```lua
module.shared.data.owner("GodAvailability", {
    id = "run-director.god-availability",
    default = {
        active = false,
        available = {},
    },
})

runtime.shared.set("GodAvailability", {
    active = true,
    available = {
        Apollo = false,
    },
})
```

Shared data reader:

```lua
module.shared.data.reader("GodAvailability", {
    id = "run-director.god-availability",
    fallback = {
        active = false,
        available = {},
    },
})

if ui.shared.read("GodAvailability").available.Apollo ~= false then
    -- draw available UI
end
```

Shared data surface:
- `runtime.shared.read(name)`
- `runtime.shared.set(name, value)` for owner declarations
- `runtime.shared.clear(name)` for owner declarations
- `ui.shared.read(name)`
- `ui.shared.set(name, value)` for owner declarations
- `ui.shared.clear(name)` for owner declarations
- `runtime.data.shared.*` and `ui.data.shared.*` are equivalent data-lane aliases

Shared data rules:
- owner and reader access is declared through `module.shared.data.*` before activation
- only the publishing module can write or clear a shared data id
- writes update live memory immediately; there is no staging, dirty flag, flush, rollback, or persistence
- draw writes through `ui.shared.set(...)` publish immediately, unlike `ui.data.write(...)`
- publish from `module.onCommit(...)` or runtime code when shared data must reflect only committed UI settings
- reads return the fallback when no active publisher exists or the publisher is disabled
- values may be scalars or tables with string/number keys
- table writes are copied once and returned as cached recursive read-only views

For table-shaped shared data, prefer a small domain helper that hides the
nested table layout and exposes semantic reads. The helper can accept either
`runtime` or `ui`, because both expose `source.shared.read(...)`.

## Cache

Declared runtime cache owned by the module. Use cache only for module scratch
state with a game-lifetime owner, not for UI settings, hashes, profiles, or
runtime-write/UI-read values.

Declarative cache:

```lua
local module, err = lib.createModule({
    pluginGuid = PLUGIN_GUID,
    config = config,
    id = "Example",
    name = "Example",
})
if not module then return end

module.cache.define({
    RunScratch = {
        domain = "currentRun",
        key = "run",
        factory = function()
            return {}
        end,
    },
})
module.ui.tab(ui.drawTab)
module.activate()
```

Runtime callbacks read declared cache refs through `runtime.data.cache`:

```lua
local runScratch = runtime.data.cache.currentRun.get("RunScratch")
runScratch.seen = true
```

Rules:
- cache declaration names must be stable identifiers
- declared cache participates in structural definition fingerprinting
- `runtime.data.cache` is valid outside draw callbacks
- current-run cache is only available from runtime data

Current run cache:

```lua
local runScratch = runtime.data.cache.currentRun.get("RunScratch")
runScratch.seen = true
```

Surface:
- `runtime.data.cache.currentRun.get(name)`
- `runtime.data.cache.currentRun.clear(name)`

Rules:
- the declaration name must be a stable identifier
- the declaration factory runs only when the bucket is missing
- the factory must return a table when provided
- cache is namespaced under one Lib-owned root on `CurrentRun`
- current-run cache is unavailable from `ui.data`

For runtime-authored values that UI needs to read, declare status with
`module.status.define(...)`. Runtime code writes through `runtime.status`; UI
code reads through `ui.status`.

## Runtime And UI Data

### `lib.createModule(opts)`

Canonical safe module-construction helper.
`pluginGuid` is the stable runtime identity. Lib owns the internal per-plugin
runtime state used for structural hot-reload tracking, hook refresh ownership,
overlay ownership, shared event refresh, cache, mutation runtime, and
live-module lookup.

```lua
local data = import("mods/data.lua")
local logic = import("mods/logic.lua").bind(data)
local ui = import("mods/ui.lua").bind(data)

local module, err = lib.createModule({
    pluginGuid = PLUGIN_GUID,
    config = config,
    modpack = PACK_ID,
    id = "ExampleModule",
    name = "Example Module",
})
if not module then return end

module.data.define(data.buildStorage())
module.status.define(data.buildStatus())
module.ui.tab(ui.drawTab)
module.ui.quickContent(ui.drawQuickContent)
module.mutation.patch(logic.buildPatchPlan)
logic.registerHooks(module)
module.activate()
```

Returns:
- `module, nil` when construction succeeds
- `nil, err` when construction fails

The returned module object is the author-facing declaration and lifecycle
surface. It has `activate()`, `isEnabled()`, metadata getters, logging helpers,
and all declaration namespaces.

`createModule(...)` intentionally does not return the prepared definition or
raw managed state. Draw callbacks receive `(host, ui)`. `ui.draw` owns
`imgui`, `widgets`, `nav`, and `control`; `ui.data` owns staged UI storage;
`ui.actions` stages commit-time intent; `ui.controls` exposes draw control refs;
`ui.hotkeys` reports hotkey statuses;
`ui.status` reads runtime-authored status; `ui.resetAll(...)` resets staged
module state and queues status reset for commit.

Runtime callbacks receive `(host, runtime)`. `runtime.data` reads committed
settings, `runtime.status` reads/writes runtime-authored status,
`runtime.data.cache` owns current-run cache, `runtime.shared` /
`runtime.controls` expose shared/control surfaces, and `runtime.hotkeys`
reports hotkey statuses.

Declare hooks on `module.hooks.*` before `module.activate()`. Runtime helper
files should receive the needed `runtime` object or narrowed read/access
closures from the module's hook-declaration code; draw/UI paths should use the
`ui` object passed to draw callbacks.

The failure path logs `module.create_failed` and does not activate or publish a
live module. Use this at pack orchestration boundaries when one invalid module
should be skipped without stopping sibling modules.

```lua
local module, err = lib.createModule(opts)
if module then
    local ok, activateErr = module.activate()
end
```

`createModule(...)` only wraps construction. Activation remains explicit through
`module.activate()`.

The runtime data surface provides:
- `runtime.data.get(alias)`
- `runtime.data.read(alias, ...)`
- `runtime.data.cache.currentRun.get(name)`
- `runtime.data.cache.currentRun.clear(name)`

The runtime status surface provides:
- `runtime.status.get(alias)`
- `runtime.status.read(alias, ...)`
- `runtime.status.write(alias, ...)`
- `runtime.status.reset(alias, ...)`

Persisted writes happen through module-owned semantic helpers or staged-state flushes:

```lua
host.setEnabled(enabled)
host.setDebugMode(enabled)
```

Normal modules should let `createModule(...)` and the module own enabled/debug
transitions. Ordinary draw-code edits stay staged and commit through the
module host flow.

`Enabled` and `DebugMode` are ordinary prepared storage aliases injected by Lib.
Do not declare them in module storage or module `config.lua`.
`Enabled` is the module behavior toggle. Lib modpack serializes it through the
module-level hash key. `DebugMode` is diagnostic-only and has `hash = false`.

`runtime.data.read(alias, ...)` is syntax sugar for `runtime.data.get(alias):read(...)`.
Scalar fields accept no extra path arguments; table handles accept the same row
path arguments as `tableHandle:read(...)`.
`runtime.status.read(alias, ...)` follows the same rule. For status table roots,
read cells through `read(alias, rowIndex, rowAlias)` or use
`runtime.status.get(alias):snapshot(...)` /
`:snapshots()` for explicit copied rows.

Rules:
- widgets and draw code should usually read staged values through `ui.data.get(...)`
- runtime/gameplay code should read committed setting values through `runtime.data.get(...):read()` or `runtime.data.read(...)`
- status declares through `module.status.define(...)` and writes through `runtime.status`
- draw code reads status through `ui.status`
- status cannot participate in hashes
- enabled toggles should write through the module host flow
- debug toggles should write through the module host flow
- profile/hash plumbing should stage values through `module.stage(...)` and commit them through `module.flush()`
- transient aliases are read from `ui.data` in draw code or internal `stagedState` plumbing
- transient aliases declare `persist = false, hash = false` and stay out of persisted config

Composite table storage is declared as one table root with a uniform row schema:

```lua
{
    type = "table",
    alias = "Tiers",
    minRows = 0,
    maxRows = 10,
    defaultRows = 1,
    row = {
        { type = "bool", alias = "Enabled", default = true },
        { type = "int", alias = "Limit", default = 2, min = 0, max = 5 },
        {
            type = "packedInt",
            alias = "PackedChoices",
            bits = {
                { alias = "ChoiceA", offset = 0, width = 1, type = "bool", default = false },
                { alias = "ChoiceMode", offset = 1, width = 2, type = "int", default = 0 },
            },
        },
    },
}
```

The table root owns `persist` and `hash`. Row fields are row-scoped
storage aliases and do not declare storage axes. Table rows are compact ordered
arrays with no row ids or holes.

Read table state through `get(...)` when using the object-factory path:

```lua
local tiers = ui.data.get("Tiers")
local enabled = tiers:read(1, "Enabled")
local enabledField = tiers:get(1, "Enabled")

local runtimeTiers = runtime.data.get("Tiers")
local committedEnabled = runtimeTiers:read(1, "Enabled")
local committedEnabledSugar = runtime.data.read("Tiers", 1, "Enabled")
```

Lib internals still expose direct table helpers on the full staged-state object:

```lua
local tiers = stagedState.table("Tiers")
tiers:append({ Enabled = true, ChoiceA = true })
tiers:write(1, "ChoiceMode", 2)
local enabled = tiers:read(1, "Enabled")
local field = tiers:get(1, "ChoiceMode")
```

Table handles:
- `runtime.data.get(alias)` returns a read-only field or table handle for committed setting aliases
- `runtime.status.get(alias)` returns a status field or table handle
- `ui.data.get(alias)` returns a writable staged field or table handle
- `ui.status.get(alias)` returns a read-only status field or table handle
- `runtime.status.write(alias, ...)` writes scalar roots, packed child aliases, or table cells
- `runtime.status.reset(alias, ...)` resets scalar roots, packed child aliases, table roots, or table cells
- `tableHandle:get(rowIndex, alias)` returns a row-cell `StorageField`
- full internal stores expose `store.table(alias)` for Lib plumbing
- full internal staged-state objects expose `stagedState.table(alias)` for Lib plumbing
- table handles are object methods; call them with colon syntax such as `tiers:read(rowIndex, alias)`
- row aliases can address scalar row roots, packed row roots, or packed child aliases
- `snapshot(rowIndex)` returns a copied row table
- `snapshots()` returns copied rows
- table storage participates in hash/profile serialization when `hash` is true

Aliases are direct flat storage identifiers. Managed storage reads and writes the
declared alias key directly; Lib-managed composite storage owns generated backing
keys internally.

Storage axis defaults:

| Declaration | Persisted config | Staged UI state | Hash/profile |
| --- | --- | --- | --- |
| omitted flags | yes | yes | yes |
| `persist = false, hash = false` | no | yes | no |
| `hash = false` | yes | yes | no |

Invalid storage combinations fail during storage validation:
- `hash = true` requires `persist = true`

Reserved aliases:
- `Enabled`
- `DebugMode`

### `stagedState`

Managed staged UI state for the module. This is Lib-owned plumbing
object; module draw callbacks receive the narrower `ui.data` adapter below.

Internal view surface (the `staged` field of the per-module state object):
- `stagedState.get(alias)`
- `stagedState.read(alias)`
- `stagedState.table(alias)`
- `stagedState.getAliasSchema(alias)`
- `stagedState.write(alias, value)`
- `stagedState.reset(alias)`

The view has no transaction powers. Dirty tracking, flush, reload, drift audit,
whole-module reset, and the queued status reset live on the module state's
lifecycle-only transaction (`state.txn`).

When a module is rendered through a live module, draw callbacks receive a
restricted author-facing `ui.data` view with:
- `get(alias)`
- `read(alias, ...)`
- `write(alias, ...)`

Draw callbacks also receive a read-only `ui.status` view with:
- `get(alias)`
- `read(alias, ...)`

Use `ui.resetAll(opts?)` for module-wide resets from draw code.

Draw action staging is not exposed on `stagedState`; use
`ui.actions.trigger(actionKey, value?)` or `ui.actions.get(actionKey)` instead.

`stagedState.get(alias)` returns a storage object: scalar and packed aliases return
`StorageField`; table roots return staged table handles. `ui.data.get(alias)` is
the author-facing entrypoint for the same staged storage objects.
`ui.data.read(alias, ...)` and `ui.data.write(alias, ...)` are convenience forwards
for custom raw ImGui draw code; they call `ui.data.get(alias):read(...)` and
`ui.data.get(alias):write(...)`.
`tableHandle:get(rowIndex, alias)` returns `StorageField` targets for widgets
and UI helpers. A storage field is a resolved leaf value target; storage and
table APIs own traversal, while widgets render the final field. Storage fields
expose `field:alias()` for schema identity and
`field:controlId()` for draw/control identity. Root control ids equal their
alias; table cell control ids are cached by the table owner and include table
alias, row index, and cell alias.

Behavior:
- persisted aliases stage in `stagedState` and only hit config on flush/commit
- transient aliases live only in `stagedState`
- staged actions are transient "last intent wins" command slots that make the
  staged state dirty and are delivered to `module.onCommit(...)`
- packed child aliases re-encode their owning packed root automatically

`stagedState.read(alias)` returns:
- staged value

## Whole-State Reset

### `ui.resetAll(opts?)`

Draw callbacks use `ui.resetAll(opts?)` when one interaction should restore the
whole module to defaults.

`ui.resetAll(...)` resets staged UI-owned, transient, and control-backed roots
during draw, then queues status roots to reset during commit. The status reset
is hidden from `commit.actions`.

Options:
- `exclude = { Alias = true }` skips specific root aliases.
- `opts` must be `nil` or a table, and `exclude` must be `nil` or a table;
  anything else fails with `lifecycle.invalid_reset_opts`.

### Live module `resetAll(opts?)`

Modpack/runtime orchestration can reset a live managed module directly through
the live-module object published by Lib activation. This is not part of the
module-author facade returned by `lib.createModule(...)`.

It resets changed UI-owned and status storage roots back to their defaults
for the live module.

Returns:
- `changed`
- `count`

Options:
- `exclude = { Alias = true }` skips specific root aliases.
- `opts` must be `nil` or a table, and `exclude` must be `nil` or a table;
  anything else fails with `lifecycle.invalid_reset_opts`.

## `module.hooks`

Reload-stable wrappers around ModUtil path hooks.

Modules declare hooks on the module object returned by
`lib.createModule(...)`. Lib scopes those declarations to the module owner id,
derived from `pluginGuid`.

### `module.hooks.wrap(path, handler)`

Registers or updates a stable ModUtil runtime `Path.Wrap(...)` dispatcher.

Also supports:
- `module.hooks.wrap(path, key, handler)`

Use the keyed form when one module registers more than one wrap against the same path.

### `module.hooks.override(path, replacement)`

Registers or updates a stable ModUtil runtime `Path.Override(...)`.

Also supports:
- `module.hooks.override(path, key, replacement)`

`replacement` must be a function. Function replacements are dispatched through
a stable wrapper so reloading updates behavior without stacking another
override.

### `module.hooks.contextWrap(path, context)`

Registers or updates a stable ModUtil runtime `Path.Context.Wrap(...)` dispatcher.

Also supports:
- `module.hooks.contextWrap(path, key, context)`

Context callbacks receive `(host, runtime, context, ...)`. The `context`
object exposes scoped hook declarations that are valid only for that ModUtil
context invocation:

- `context.wrap(path, handler)`

Do not store the `context` object. Its helpers are closed as soon as the
context callback returns.

Use this for ModUtil patterns that need an inner `Path.Wrap(...)` during one
outer contextual call:

```lua
module.hooks.contextWrap("DeathPresentation", function(host, runtime, context)
    context.wrap("wait", function(base, duration, tag, persist)
        if host.isEnabled() and runtime.data.read("SkipDeathCutscene") then
            return
        end
        return base(duration, tag, persist)
    end)
end)
```

These APIs are only valid before `module.activate()`. Lib-owned ModUtil
dispatchers are private infrastructure, not a public owner-token surface.

Hook callbacks run only while their module instance is active, from the end of
`module.activate()` on. Lib itself calls hooked game functions (for example
`Destroy` for overlay components) while a reload swaps generations; there a wrap
calls `base(...)` unchanged and a context wrap establishes no context. An
override has no base to fall back to, so it raises `managed_module.not_activated`
when called then; do not override a game function Lib calls.

### Typical module pattern

```lua
local function registerHooks(module)
    module.hooks.wrap("GetEligibleLootNames", function(host, runtime, base, ...)
        local result = base(...)
        if host.isEnabled() and runtime.data.read("FeatureEnabled") then
            -- inspect or transform the wrapped call here
        end
        return result
    end)
end

local PLUGIN_GUID = _PLUGIN.guid
local data = import("mods/data.lua")
local ui = import("mods/ui.lua").bind(data)

local module, err = lib.createModule({
    pluginGuid = PLUGIN_GUID,
    config = config,
    modpack = PACK_ID,
    id = MODULE_ID,
    name = "Example Module",
})
if not module then return end

module.data.define(data.buildStorage())
module.ui.tab(ui.drawTab)
registerHooks(module)
module.activate()
```

When `module.activate()` runs, activation installs the declarations currently
recorded on `module.hooks` and deactivates hooks omitted by a later module
instance for the same module owner id.

## `module.overlays`

Module-scoped retained HUD projections for shared overlay placement.

Overlay visibility has four gates:
- Lib follows `ShowingCombatUI` by default. A line, table or rows element can set
  `hudVisibility = "independent"` to ignore this gate; omitted or `"follow"`
  preserves existing behavior.
- Each overlay can also provide its own `visible` boolean or callback.
- Lib-hosted ImGui configuration windows acquire a UI suppression token while
  open. Any active token hides the entire overlay layer until released.
- Lib's developer hotkey `Ctrl+Alt+F10` hides the entire overlay layer until
  pressed again or the game restarts (a Lib reload keeps it).

HUD-independent overlays still respect their own visibility and configuration
UI suppression. They share normal component ownership and cleanup, and retain
their stack positions when HUD-following neighbors hide. This is not a guarantee
of drawing above fullscreen menus or surviving absent native HUD components.
Text callbacks may still refresh hidden overlays so they are fresh when shown.

Lib draws one HUD-independent mod marker at the top of `topRightStack`: the line
`Modded · <hash>`, where `<hash>` is the combined fingerprint of every enabled
pack (see [HASH_PROFILE_ABI.md](docs/modpack-authors/HASH_PROFILE_ABI.md#hud-fingerprint)).
The line shows while a standalone module (fallback UI, no coordinated pack) runs
or while a combined hash is shown; without a hash it reads just `Modded`.
Standalone modules are not part of the hash.
While the victory (RunClear) screen is open, all regular Lib-managed overlays are
hidden, including HUD-independent overlays. A single top-right victory label
repeating the marker's line appears in the marker's place when the marker would
show. Normal overlays resume on close. Configuration-window suppression still
applies.

Lib modpack and fallback module UIs use this gate so configuration UI and
gameplay overlays are mutually exclusive on screen.

Managed regions (listed as `module.overlays.regions`, a read-only
`{ [name] = true }` proxy; iterate it with `pairs`, since `next` and `#` do not
apply):
- `topRightStack`: a right-anchored stack starting at the position of the
  victory screen's top-right `Modded` label. Lib's mod marker sits here, so it
  hands off to the victory label in place when RunClear opens.
- `middleRightStack`: a right-anchored vertical stack used for module status text.
- `centerLowerStack`: a centered stack in the lower half of the screen.
- `victoryStack`: a right-anchored stack directly beneath the top-right `Modded`
  label on the victory (RunClear) screen. Lines and tables placed here are
  HUD-independent regardless of `hudVisibility`; they are visible only while
  RunClear is open, the `Modded` label is eligible, no configuration-window
  suppression is active, and their own `visible` passes. They are hidden at all
  other times.

Order bands:
- `module.overlays.order.system`
- `module.overlays.order.modpack`
- `module.overlays.order.module`
- `module.overlays.order.debug`

### Module `module.overlays`

Modules declare overlay structure on the returned module before activation:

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

Retained element names are local to the module owner id derived from
`pluginGuid` and do not collide across modules.

Overlay declarations are validated when declared: an unknown `region`, a
malformed `columns` list, `maxRows` or `segmentGap`, a non-positive `onInterval` period, or
bad `onInterval` opts (`opts.when` must be a function) fails the declaration
call with `overlays.invalid_registration`, not `module.activate()`.

### `module.overlays.createLine(name, spec)`

Declares one retained display line. Lines can use a one-column convenience shape:

```lua
module.overlays.createLine("message", {
    region = "middleRightStack",
    minWidth = 120,
})
```

or explicit columns:

```lua
module.overlays.createLine("summary.rta", {
    region = "middleRightStack",
    columnGap = 20,
    columns = {
        { key = "label", minWidth = 40 },
        { key = "time", minWidth = 80 },
    },
})
```

Projection callbacks update lines through `overlay.setLine(name, values)`.

### `module.overlays.createTable(name, spec)`

Declares one fixed-capacity retained table projection:

```lua
module.overlays.createTable("runs", {
    region = "middleRightStack",
    maxRows = 10,
    columnGap = 20,
    columns = {
        { key = "label", minWidth = 80 },
        { key = "igt", minWidth = 78 },
        { key = "rta", minWidth = 78 },
    },
})
```

Rows beyond `maxRows` are ignored. Unused retained rows are hidden. Projection callbacks update
tables through `overlay.setTable(name, rows)`.

### `module.overlays.createRows(name, spec)`

Declares fixed-capacity retained rows whose content is an ordered list of
segments, for rows that mix text and inline icons:

```lua
module.overlays.createRows("guide", {
    region = "middleRightStack",
    maxRows = 4,
    segmentGap = 4,
    textArgs = { Font = module.overlays.fonts.label },
})

overlay.setRows("guide", {
    { segments = {
        { text = "Choose #23" },
        { icon = "ExampleMod_Boon", scale = 0.5, width = 24 }, -- a name registered on Icons
        { icon = "ExampleMod_Gold", scale = 0.5, width = 40, suffix = "x2" },
    } },
})
overlay.refresh("guide")
```

Spec fields: `region`, `order`, `maxRows` (required), `hudVisibility`,
`visible`, `componentName`, `segmentGap` (space between segments, default 6)
and `textArgs` (style for every segment; the region owns font size and
justification).

Each row is `{ segments = { ... } }` in reading order (left to right). A segment is
either text, `{ text = "...", width = px }`, or an icon,
`{ icon = "<Icons name>", scale = n, width = px, suffix = "...", offset = px }`. An icon
segment draws `{!Icons.<icon>}` followed by its optional `suffix` in one text
box created with `TextSymbolScale = scale`; `icon` must be an identifier
registered on the game's `Icons` table, and the drawn size is the icon frame
size times `scale`. The frame includes any transparent padding, so the visible
art can sit off its slot: `offset` (screen px, default 0, may be negative)
shifts only that segment's text box horizontally, positive to the right,
without moving other segments or changing the row's total width.

Placement: in right-anchored regions the last segment sits at the region edge
and each earlier segment sits to the left of the widths after it plus
`segmentGap`; every segment except the first needs a `width`, and the first is
right-justified against its neighbour. In `centerLowerStack` every segment needs
a `width` and the row's total width is centered. Lib does not measure text, so a
`width` is the slot the segment occupies.

Each segment has its own HUD text box. A text change updates the box in place; a
changed position, `offset` or `scale` recreates only that segment's box. Segments a row no
longer has, and rows beyond the projected ones, are hidden. Rows beyond
`maxRows` are ignored. An invalid row (bad segment, missing width, non-identifier
icon, non-finite `offset`) warns with `overlays.invalid_rows` and renders blank; the other rows still
render.

### Projection Events

Supported retained overlay events:

- `module.overlays.onCommit(function(host, runtime, overlay, commit) ... end)`
- `module.overlays.onInterval(name, seconds, function(host, runtime, overlay, event) ... end, opts)`
- `module.overlays.afterHook(path, function(host, runtime, overlay, event) ... end)`

`host` is the normal module utility projection. `runtime` is the runtime
callback object. The retained overlay projection exposes named retained updates:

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

Pack HUD overlays and overlay suppression are owned internally by Lib modpack.
Overlay UI suppression is not a public module-author API.

## `module.fallbackUi`

Fallback UI provides the module-owned ROM GUI callsites used when a module is
not being coordinated by Lib modpack.

### `module.fallbackUi.attachGuiOnce(register)`

Registers stable no-op-safe fallback UI callbacks once for the module's plugin
guid. Call this before `module.activate()`. `register` must be a function; any
other value fails the call with `fallback_ui.invalid_args`.

The callback still owns the actual ROM registration, so it runs from the module
context:

```lua
module.fallbackUi.attachGuiOnce(function(fallbackUi)
    rom.gui.add_imgui(fallbackUi.renderWindow)
    rom.gui.add_to_menu_bar(fallbackUi.addMenuBar)
end)
```

Behavior:
- `attachGuiOnce(...)` prevents callback stacking across hot reloads
- `module.activate()` installs or swaps the active fallback UI runtime
- callbacks no-op until a runtime is active
- fallback UI suppresses its window/menu when the module's pack is coordinated
- the fallback window draws the shared module frame (see `module.ui`):
  `Enabled`, then, while enabled, the header, the module tabs, and Lib's
  `Hotkeys & Advanced` tab with `Debug Mode` and `Resync State`
- the header and active tab commit once per frame through `commitIfDirty()`

## Draw Actions

Draw callbacks expose `ui.actions` for transient UI intent:

- `ui.actions.get(actionKey)`
- `ui.actions.trigger(actionKey, value?)`

`ui.actions.get(actionKey)` returns a ref:

- `action:stage(value)`
- `action:read()`
- `action:clear()`
- `action:has()`

Action refs are object handles; call their methods with colon syntax.
`ui.actions.trigger(actionKey, value?)` is shorthand for staging a declared action;
when `value` is omitted it stages `true`. Use `ui.shared.emit(...)` to queue
shared events from draw callbacks.

Runtime commit callbacks receive the same action snapshot through
`commit.actions`:

- `commit.actions.get(actionKey)`
- `commit.actions.hasAny()`

`commit.actions.get(actionKey)` returns a read-only ref with:

- `action:read()`
- `action:has()`

Use `ui.actions.trigger(actionKey, value)` in draw code, or
`ui.actions.get(actionKey)` when a widget needs an action ref.

Declare action handlers with `module.actions.define(...)`. Handlers run during
commit after staged state flush and mutation sync, so `runtime.data` reads the
values just committed by the draw that staged the action:

```lua
module.actions.define({
    StartRecording = function(host, runtime, value)
        host.logIf("Starting recording")
        runtime.status.write("RecordingEnabled", value == true)
    end,
})
```

Handlers receive the callback host, runtime context, and staged action `value`.
Actions may update status, but status is not a mutation input. Mutation sync is
driven by committed UI-owned settings changes; use normal UI-owned storage for
values that should affect `module.mutation.patch(...)`.

Action handlers, queued shared events, and `module.onCommit(...)` observers are
post-commit side effects. If one fails after config flush and mutation sync
succeed, Lib logs the failure and continues cleanup; it does not roll back the
committed config.

## Draw Widgets

Immediate-mode widget helpers are available on the module draw object as
`draw.widgets`.

Built-ins:
- `draw.widgets.separator()`
- `draw.widgets.text(text, opts?)`
- `draw.widgets.button(label, opts?)`
- `draw.widgets.confirmButton(id, label, opts?)`
- `draw.widgets.inputText(target, opts?)`
- `draw.widgets.dropdown(target, opts?)`
- `draw.widgets.packedDropdown(target, opts?)`
- `draw.widgets.getPackedChoiceAlias(target, opts?)`
- `draw.widgets.radio(target, opts?)`
- `draw.widgets.packedRadio(target, opts?)`
- `draw.widgets.stepper(target, opts?)`
- `draw.widgets.slider(target, opts?)`
- `draw.widgets.steppedRange(minTarget, maxTarget, opts?)`
- `draw.widgets.checkbox(target, opts?)`
- `draw.widgets.packedCheckboxList(target, opts?)`

These are direct immediate-mode helpers. `draw.widgets` is bound to the current
`imgui` for the render call. Value widgets accept `StorageField` refs:

```lua
function ui.drawTab(host, ui)
    local draw = ui.draw
    local state = ui.data

    draw.widgets.checkbox(state.get("FeatureEnabled"), {
        label = "Enable Feature",
    })

    draw.imgui.SameLine()
    draw.widgets.dropdown(state.get("Mode"), {
        label = "Mode",
        values = { "Default", "Custom" },
    })
end
```

Use `state.get(alias)` for root storage fields, and
`tableHandle:get(rowIndex, alias)` for table-backed fields:

```lua
local mode = state.get("Mode")
draw.widgets.dropdown(mode, opts)

local rows = state.get("Rows")
draw.widgets.packedDropdown(rows:get(1, "PackedChoices"), opts)
```

`getPackedChoiceAlias(...)` returns the selected child alias for packed
dropdown/radio use cases, or `nil` when the selected choice is none or
multiple. It uses the same `selectionMode` option as `packedDropdown(...)` and
`packedRadio(...)`.

Interactive widgets may optionally stage a draw action with
`action = ui.actions.get("ActionName")`. Buttons stage `value` or `true` when
`value` is omitted. Value widgets keep their normal data edit and stage the
edited value by default unless `value` is provided.

## Draw Navigation

Navigation helpers are available on the module draw object as `draw.nav`.

### `draw.nav.verticalTabs(opts)`

Simple immediate-mode vertical tab rail.

Inputs:
- `id`
- `tabs`
- `activeKey`
- optional `navWidth`
- optional `height`

Each tab entry may include:
- `key`
- `label`
- optional `group`
- optional `color`

Returns:
- next `activeKey`
