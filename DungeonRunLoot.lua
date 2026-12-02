local _, addon = ...

local function GetPublicValue(value)
    if not (issecretvalue and issecretvalue(value)) then return value end
end

local function EscapePattern(text)
    return (text:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1"))
end

local patternsByFormat = {}
local function GetPattern(format)
    local cached = patternsByFormat[format]
    if cached then return cached end
    local parts, order, from = {}, {}, 1
    while true do
        local first, last, position, kind = format:find("%%(%d*%$?)([sd])", from)
        if not first then break end
        parts[#parts + 1] = EscapePattern(format:sub(from, first - 1))
        parts[#parts + 1] = kind == "d" and "([%d.,]+)" or "(.+)"
        order[#order + 1] = tonumber(position:match("%d+")) or (#order + 1)
        from = last + 1
    end
    parts[#parts + 1] = EscapePattern(format:sub(from))
    cached = {pattern = table.concat(parts), order = order}
    patternsByFormat[format] = cached
    return cached
end

function addon.MatchDungeonRunText(message, format, placement)
    message = GetPublicValue(message)
    if type(message) ~= "string" or type(format) ~= "string" then return end
    local cached = GetPattern(format)
    if #cached.order == 0 then return end
    local prefix = placement == "anywhere" and "" or "^"
    local suffix = placement and "" or "$"
    local captures = {message:match(prefix .. cached.pattern .. suffix)}
    if #captures == 0 then return end
    local values = {}
    for i, index in ipairs(cached.order) do values[index] = captures[i] end
    return unpack(values, 1, #cached.order)
end
local MatchLootMessage = addon.MatchDungeonRunText

local function ParseLootAmount(text)
    if type(text) == "string" then return tonumber((text:gsub("%D", ""))) end
    if type(text) == "number" then return text end
end

local function GetItemLinkKey(link)
    return type(link) == "string" and link:match("|H(item:[^|]+)|h")
end

local function AddItem(run, link, count)
    local key = GetItemLinkKey(link)
    if not key then return end
    run.items = run.items or {}
    for _, item in ipairs(run.items) do
        if item.key == key then
            item.count = item.count + count
            return true
        end
    end
    run.items[#run.items + 1] = {link = link, key = key, count = count}
    return true
end

local function OnLootChat(run, message)
    message = GetPublicValue(message)
    if type(message) ~= "string" then return end
    message = message:gsub("|HlootHistory:[^|]*|h.-|h:?%s*", "")
    local link, count = MatchLootMessage(message, LOOT_ITEM_SELF_MULTIPLE)
    if not link then link = MatchLootMessage(message, LOOT_ITEM_SELF) end
    if link then return AddItem(run, link, ParseLootAmount(count) or 1) end
end

local function OnMoneyChat(run, message)
    local amount = MatchLootMessage(message, YOU_LOOT_MONEY or "You loot %s")
        or MatchLootMessage(message, LOOT_MONEY_SPLIT or "Your share of the loot is %s.")
        or MatchLootMessage(message, YOU_LOOT_MONEY_GUILD) or MatchLootMessage(message, LOOT_MONEY_SPLIT_GUILD)
    if not amount then return end
    amount = amount:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    local coins = 10000 * (ParseLootAmount(MatchLootMessage(amount, GOLD_AMOUNT or "%d Gold", "anywhere")) or 0)
        + 100 * (ParseLootAmount(MatchLootMessage(amount, SILVER_AMOUNT or "%d Silver", "anywhere")) or 0)
        + (ParseLootAmount(MatchLootMessage(amount, COPPER_AMOUNT or "%d Copper", "anywhere")) or 0)
    if coins == 0 then return end
    run.lootedCoins = (run.lootedCoins or run.gold or 0) + coins
    return true
end

function addon.UpdateDungeonRunLoot(run, event, ...)
    if event == "CHAT_MSG_LOOT" then return OnLootChat(run, ...)
    elseif event == "CHAT_MSG_MONEY" then return OnMoneyChat(run, ...)
    elseif event == "GET_ITEM_INFO_RECEIVED" then
        local id = GetPublicValue((...))
        for _, item in ipairs(run.items or {}) do
            if id == tonumber(item.key:match("^item:(%d+)")) and item.price == nil then return true end
        end
    end
end

function addon.DungeonRunLootValue(run)
    local value = run.lootedCoins or run.gold or 0
    local getItem = C_Item and C_Item.GetItemInfo or GetItemInfo
    for _, item in ipairs(run.items or {}) do
        if item.price == nil and getItem then
            local ok, _, _, _, _, _, _, _, _, _, _, price = pcall(getItem, item.link)
            price = ok and GetPublicValue(price)
            if type(price) == "number" then item.price = price end
        end
        value = value + item.count * (item.price or 0)
    end
    return value
end
