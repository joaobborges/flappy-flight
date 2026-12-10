# Settings panel API on Forever

Ticket: [#21](https://github.com/joaobborges/flappy-flight/issues/21). Research date: 2026-12-10.
Client: WoW: Forever 1.60.1, interface 16001 (mainline "Midnight" client).
Related code: `FlappyFlight/Core/Init.lua` on branch `claude/project-thread-h24g0h` (`FlappyFlightDB.settings`, `ns.DEFAULTS`, `ns.Command`).

## Short answer

1. **Use the `Settings` API (vertical layout).** Forever 1.60.1 has the same `Blizzard_Settings.lua` as Retail `live`: the two files are byte-identical. [1][2]
   Call order: `Settings.RegisterVerticalLayoutCategory(name)` -> `Settings.RegisterAddOnSetting(...)` (or `Settings.RegisterProxySetting(...)`) -> `Settings.CreateCheckbox(category, setting, tooltip)` -> `Settings.RegisterAddOnCategory(category)`. [1]
2. **All functions in the ticket exist on Forever, except `InterfaceOptions_AddCategory`.** No file in the Forever 1.60.1 UI source contains `InterfaceOptions_AddCategory` or `InterfaceOptionsFrame_OpenToCategory`, also not in `Blizzard_Deprecated`. [3]
3. **Open the panel:** `Settings.OpenToCategory(category:GetID())`. The argument is the **numeric** ID from `category:GetID()`, not the name. [1][4]
4. **Signature changes since 10.2.7** (from the Blizzard source at each tag, [5]):
   - **11.0.0:** `Settings.CreateCheckBox` -> `Settings.CreateCheckbox` (lower-case "b"). Also `CreateCheckBoxInitializer`/`WithOptions`. The old name is not in the Forever source.
   - **11.0.2:** `Settings.RegisterAddOnSetting` changed from `(category, name, variable, variableType, defaultValue)` to `(category, variable, variableKey, variableTbl, variableType, name, defaultValue)`. The setting now reads and writes `variableTbl[variableKey]` directly.
   - **12.0.0:** `Settings.OpenToCategory` now calls `C_SettingsUtil.OpenSettingsPanel(categoryID, scrollToElementName)` and **returns nothing**. Before 12.0.0 it returned the result of `SettingsInbound.OpenToCategory` (true if the category was found).
5. **Two traps for our code** (details in "Notes for Flappy Flight"):
   - `RegisterAddOnSetting` writes the default value into the table when the key is `nil`. Our `share` setting must stay `nil` until the player answers the first-login question (ticket #12). Do not register `share` with `RegisterAddOnSetting`.
   - The setting keeps a reference to the table that we give it. If code replaces `ns.db.settings` with a new table, the panel writes to the old table.

## API on Forever 1.60.1

Source: Gethe/wow-ui-source, branch `forever`, commit [`733304d`][1] ("1.60.1 (71346)"), file `Interface/AddOns/Blizzard_Settings_Shared/Blizzard_Settings.lua`.

| Function | Signature on Forever 1.60.1 | Returns |
|---|---|---|
| `Settings.RegisterVerticalLayoutCategory` | `(name)` | `category, layout` |
| `Settings.RegisterVerticalLayoutSubcategory` | `(parentCategory, name)` | `subcategory, layout` |
| `Settings.RegisterCanvasLayoutCategory` | `(frame, name)` | `category, layout` |
| `Settings.RegisterCanvasLayoutSubcategory` | `(parentCategory, frame, name)` | `subcategory, layout` |
| `Settings.RegisterAddOnCategory` | `(category)` | nothing |
| `Settings.RegisterAddOnSetting` | `(categoryTbl, variable, variableKey, variableTbl, variableType, name, defaultValue)` | `setting` |
| `Settings.RegisterProxySetting` | `(categoryTbl, variable, variableType, name, defaultValue, getValue, setValue)` | `setting` |
| `Settings.CreateCheckbox` | `(category, setting, tooltip)` | `initializer` |
| `Settings.OpenToCategory` | `(categoryID, scrollToElementName)` | nothing |
| `Settings.GetSetting` / `GetValue` / `SetValue` / `NotifyUpdate` | `(variable)` / `(variable)` / `(variable, value, force)` / `(variable)` | |
| `Settings.VarType` | `{ Boolean = "boolean", String = "string", Number = "number" }` | |
| `Settings.Default` | `{ True = true, False = false }` | |

Facts from the Forever source:

- **`variable`** is a global ID for the setting. It must not be the same as an ID of another add-on. Blizzard tells authors to put the add-on name in front of it. [6]
- **`variableType` and `defaultValue` must agree.** If `variableType` is `nil`, the type of `defaultValue` is used. A different type raises an error. [6]
- **`RegisterAddOnSetting`** asserts that `variableTbl` is a table. If `variableTbl[variableKey] == nil`, it writes `defaultValue` into it. Later reads and writes go to `variableTbl[variableKey]`. [6]
- **`setting:SetValueChangedCallback(function(setting, value) ... end)`** runs our code when the value changes. [6]
- **`setting:NotifyUpdate()`** (or `Settings.NotifyUpdate(variable)`) reads the value again and fires the change callbacks. Use it after code (for example a slash command) writes to the table directly. [6]
- **`Settings.OpenToCategory`** calls `C_SettingsUtil.OpenSettingsPanel`. The client sends the event `SETTINGS_PANEL_OPEN`, and `SettingsPanelMixin:OnEvent` calls `SettingsPanelMixin:OpenToCategory(id)`, which shows the panel and selects the category. [4]
- **`C_SettingsUtil.OpenSettingsPanel`** has `HasRestrictions = true` and `SecretArguments = "AllowedWhenUntainted"` in the API documentation of Forever and Retail. The `classic_era` documentation does not have the `SecretArguments` line. [7] The documentation does not say what the restriction is. **Not confirmed:** whether add-on code can open the panel in combat or in an instance on Forever. Test this in the game.
- **Blizzard example.** `Blizzard_ImplementationReadme.lua` in the Forever source has a full example with `RegisterProxySetting`, `RegisterAddOnSetting`, `CreateCheckbox`, `RegisterAddOnCategory` and `OpenToCategory(category:GetID())`. [8] The example below follows it.

## Minimum example

Saved variable in the `.toc`: `## SavedVariables: FlappyFlightDB` (already there). The code uses the add-on namespace; it makes no globals. It runs after `LoadDB()`, so `ns.db.settings` exists and has the defaults.

```lua
-- FlappyFlight/UI/Options.lua (add to the .toc after Core\Init.lua)
local addonName, ns = ...

local category -- the Settings category, kept for /ff options

local function Build()
    local s = ns.db.settings
    category = Settings.RegisterVerticalLayoutCategory("Flappy Flight")

    -- Checkbox bound to FlappyFlightDB.settings.autoOpen.
    local setting = Settings.RegisterAddOnSetting(category,
        "FLAPPYFLIGHT_AUTO_OPEN",   -- variable: unique ID, add-on name in front
        "autoOpen",                 -- variableKey: key in the table
        s,                          -- variableTbl: FlappyFlightDB.settings
        Settings.VarType.Boolean,   -- variableType
        "Open the game at takeoff", -- name shown in the panel
        ns.DEFAULTS.autoOpen)       -- defaultValue (also used by the "Defaults" button)
    setting:SetValueChangedCallback(function(_, value)
        -- Apply the change at once if necessary. The table already has the new value.
    end)
    Settings.CreateCheckbox(category, setting, "Open the game window when a flight starts.")

    Settings.RegisterAddOnCategory(category)
end

ns.Listen("Ready", Build) -- "Ready" fires after LoadDB() in ADDON_LOADED

ns.Command("options", function()
    if category then Settings.OpenToCategory(category:GetID()) end
end, "open the options panel")
```

For a setting that has to stay `nil` until the player chooses (our `share`), use a proxy setting. It does not write a default into the table:

```lua
local share = Settings.RegisterProxySetting(category, "FLAPPYFLIGHT_SHARE",
    Settings.VarType.Boolean, "Share scores with my guild", false,
    function() return ns.db.settings.share == true end,   -- getValue
    function(value) ns.Share.Set(value) end)              -- setValue: same path as /ff share
Settings.CreateCheckbox(category, share, "Send your scores to your guild.")
```

`ns.Share.Set` is an example name. Use the function that `/ff share` calls now (in `UI/Share.lua` it is `Share.Set(on)`).

## Notes for Flappy Flight

1. **`share` (ticket #12).** `RegisterAddOnSetting` with default `false` writes `false` when `share == nil` (see [6], `SecureSetVariableTblDefaultValue`). Then the first-login Yes/No window does not show, because `UI/Share.lua` shows it only when `ns.db.settings.share == nil`. Use `RegisterProxySetting` for `share`.
2. **Keep the same table.** `AddOnSettingMixin` keeps `variableTbl` ([6]). `LoadDB()` keeps the old `db.settings` table if it is a table, so this is safe now. If a future "reset settings" command makes a new table, it must change the values in the old table, not replace it. Or use proxy settings, which read `ns.db.settings` each time.
3. **Slash commands change the same values.** `/ff auto`, `/ff alerts` and `/ff debug` write to `ns.db.settings` directly (`Toggle` in `UI/Share.lua`). The panel reads the values again each time it opens ([4], `SettingsPanelMixin:OnShow` re-initializes the category). If the panel is open at the same time, it can show an old value. After a slash command changes a value, call `Settings.NotifyUpdate("FLAPPYFLIGHT_AUTO_OPEN")` (only when the setting is registered).
4. **Register once.** Build the category one time, in `Ready`. Registering the same `variable` two times is an error risk.
5. **Category ID is a number.** TipTac (which ships `TipTac_Forever.toc` with `## Interface: 16001`) sets `category.ID = categoryName` (a string) and then calls `Settings.OpenToCategory(category:GetID())`. [9] The API documentation for Forever gives the argument type `number`. [7] Do not copy that part. Keep the ID that `RegisterVerticalLayoutCategory` gives.

## Public add-ons that target Forever

- **TipTac** (`frozn/TipTac`, `TipTac/TipTac_Forever.toc`, `## Interface: 16001`) uses `Settings.RegisterCanvasLayoutCategory`, `Settings.RegisterAddOnCategory` and `Settings.OpenToCategory` when `Settings.RegisterAddOnCategory` exists, else `InterfaceOptions_AddCategory`. [9] This shows that a Forever add-on uses the `Settings` API. I did not find a public Forever add-on that uses `RegisterAddOnSetting` with a vertical layout. The Blizzard source and readme are the primary source for that path.

## Not confirmed for Forever

- In-game test: none. All facts come from the Blizzard UI source for Forever 1.60.1 and from add-on source.
- The restriction on `C_SettingsUtil.OpenSettingsPanel` (`HasRestrictions`): unknown whether combat or instances block it. Suggested guard: `if InCombatLockdown() then ns.Print("Not in combat.") return end`, until a test shows it is not necessary.
- Warcraft Wiki (warcraft.wiki.gg): the network of this research session blocked the site, so I could not read the pages `API Settings.OpenToCategory`, `API Settings.RegisterAddOnSetting` and the 11.0.2/12.0.0 API change pages. The version history above comes from the Blizzard source at each patch tag ([5]), not from the wiki.
- CurseForge and Wago: also blocked. The add-on search used GitHub only.

## Sources

1. Gethe/wow-ui-source, branch `forever` (1.60.1, build 71346), `Blizzard_Settings.lua`: <https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_Settings_Shared/Blizzard_Settings.lua> (lines 119-198, 388-396). Compared with branch `live` (commit `80b603e`): no difference.
2. Gethe/wow-ui-source, branch `live`, same file: <https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_Settings_Shared/Blizzard_Settings.lua>
3. Search of the full `Interface/` tree of the `forever` branch (commit `733304d`) for `InterfaceOptions_AddCategory` and `InterfaceOptionsFrame_OpenToCategory`: no result.
4. `Blizzard_SettingsPanel.lua`, branch `forever`: <https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_Settings_Shared/Blizzard_SettingsPanel.lua> (`OnEvent` line 144, `Open` line 305, `OpenToCategory` line 313). `Blizzard_Category.lua` (`SettingsCategoryMixin:Init` / `GetID`, numeric ID from a counter).
5. `Blizzard_Settings.lua` at tags `10.2.7`, `11.0.0`, `11.0.2`, `11.2.7`, `12.0.0`, `12.0.5`: <https://github.com/Gethe/wow-ui-source/blob/11.0.2/Interface/AddOns/Blizzard_Settings_Shared/Blizzard_Settings.lua>, <https://github.com/Gethe/wow-ui-source/blob/12.0.0/Interface/AddOns/Blizzard_Settings_Shared/Blizzard_Settings.lua> (change the tag in the URL for the others).
6. `Blizzard_Setting.lua`, branch `forever`: <https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_Settings_Shared/Blizzard_Setting.lua> (type checks lines 23-57, `NotifyUpdate` line 185, `SetValueChangedCallback` line 265, `AddOnSettingMixin` lines 388-445). `Blizzard_SettingsInbound.lua` line 208.
7. `SettingsUtilDocumentation.lua`, branch `forever`: <https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_APIDocumentationGenerated/SettingsUtilDocumentation.lua>. Compared with `live` (same) and `classic_era` (no `SecretArguments`).
8. `Blizzard_ImplementationReadme.lua`, branch `forever`: <https://github.com/Gethe/wow-ui-source/blob/733304ddcbc8d5253be566457fd2e95f59985d76/Interface/AddOns/Blizzard_Settings_Shared/Blizzard_ImplementationReadme.lua> (example lines 50-100, "Opening Settings to a Category" lines 199-211).
9. TipTac, commit `324402c`: `TipTac/TipTac_Forever.toc` and `LibFroznFunctions-1.0.lua` lines 1844-1900: <https://github.com/frozn/TipTac/blob/324402cf5663258b413d108b33f3bb246d5c71c9/TipTac/libs/LibFroznFunctions-1.0/LibFroznFunctions-1.0.lua#L1844-L1900>
