-- Loads the item database (the load-on-demand addon ItemPlanner_Data) the first time it is needed.

local _, ns = ...

local Data = {}
ns.Data = Data

local DATA_ADDON = "ItemPlanner_Data"

local function loadAddOn(name)
    if C_AddOns and C_AddOns.LoadAddOn then
        return C_AddOns.LoadAddOn(name)
    end
    return LoadAddOn(name)
end

-- Returns the data table, or nil and a message saying what is wrong.
function Data.Load()
    if ns.data then
        return ns.data
    end
    local started = debugprofilestop()
    local loaded, reason = loadAddOn(DATA_ADDON)
    if not loaded then
        if reason == "MISSING" then
            return nil, "the item database (ItemPlanner_Data) is not installed or not built yet. See DatabaseBuilder/README.md."
        end
        local text = reason and _G["ADDON_" .. tostring(reason)] or tostring(reason)
        return nil, ("the item database (ItemPlanner_Data) did not load: %s. Check it is enabled in the AddOns list."):format(text)
    end
    local D = ItemPlannerData
    if type(D) ~= "table" or type(D.items) ~= "table" then
        return nil, "ItemPlanner_Data loaded but holds no items. Rebuild it (DatabaseBuilder/README.md)."
    end
    if D.formatVersion ~= ns.DATA_FORMAT then
        return nil, ("ItemPlanner_Data is format %s and this version of ItemPlanner reads format %d. Rebuild the database."):format(
            tostring(D.formatVersion), ns.DATA_FORMAT)
    end
    for i, name in ipairs(ns.FIELD_NAMES) do
        if not D.fields or D.fields[i] ~= name then
            return nil, "ItemPlanner_Data has a different item layout from this version of ItemPlanner. Rebuild the database."
        end
    end

    local count = 0
    for _ in pairs(D.items) do
        count = count + 1
    end
    Data.count = count
    Data.loadMs = debugprofilestop() - started
    if UpdateAddOnMemoryUsage and GetAddOnMemoryUsage then
        UpdateAddOnMemoryUsage()
        Data.loadingKB = GetAddOnMemoryUsage(DATA_ADDON) -- includes what loading used and has not freed yet
    end
    local version, buildNumber = GetBuildInfo()
    Data.clientBuild = version .. "." .. buildNumber
    Data.buildMismatch = D.build ~= Data.clientBuild
    ns.data = D
    if Data.buildMismatch then
        ns.Print(("the item database was built for game build %s and the game is %s. Numbers may be out of date until it is rebuilt."):format(
            tostring(D.build), Data.clientBuild))
    end
    return D
end

-- Memory the database keeps, in KB, or nil when the game cannot say. Runs a full garbage collection
-- first, which can stall the game briefly, so only call it when the player asks (/ip info).
function Data.KeptKB()
    if not (UpdateAddOnMemoryUsage and GetAddOnMemoryUsage) then
        return nil
    end
    pcall(collectgarbage, "collect")
    UpdateAddOnMemoryUsage()
    return GetAddOnMemoryUsage(DATA_ADDON)
end
