-- The half of the mod shop that decides who may open it, and tells other
-- resources what was bought. Parts change in the player's game (client.lua);
-- others see them on the car without any help (N143).
--
-- With CONFIG.restricted, a player needs command.modshop.
--
-- Changing a car is the server's to allow. Before any change, the client asks
-- here; with CONFIG.approver set, that resource decides, from its own records:
--   Resource.export("modshopApprove", function(ctx, player, model, total, parts)
--       return true                  -- or false, "Why not, for the player"
--   end)
-- Without one, every change is allowed. The money itself is read and taken on
-- the client, from the game's cash and bank.
--
-- For other server resources, after the change:
--   Events.on("modshop:bought", function(_, player, model, total, parts) end)
-- model is the vehicle's model name, total what was charged (always 0 with
-- CONFIG.pay = "free", the default), parts a list of "Slot: Part" lines.

local MAX_PARTS = 64
local MOST = 10000000      -- a total past this is a lie

Net.expose("modshop:ask", { args = {}, rate = "2/s" })
Net.expose("modshop:bought", { args = { "string", "integer", "table" }, rate = "10/m" })
Net.expose("modshop:approve", { args = { "integer", "string", "integer", "table" }, rate = "20/m" })

-- A client's list of "Slot: Part" lines, checked and cut to size.
local function partLines(parts)
    local list = {}
    for i, line in ipairs(parts) do
        if i > MAX_PARTS then
            break
        end
        if type(line) == "string" then
            list[#list + 1] = line:sub(1, 96)
        end
    end
    return list
end

Events.on("modshop:approve", function(ctx, id, model, total, parts)
    local player = ctx.source
    local function answer(ok, reason)
        Net.toClient(player, "modshop:approved", id, ok, reason)
    end
    if #model > 64 or total < 0 or total > MOST then
        return answer(false, "The shop couldn't read that change.")
    end
    if CONFIG.restricted and not Permissions.has(player, "command." .. CONFIG.command) then
        return answer(false, "You may not use the mod shop here.")
    end
    if CONFIG.pay == "free" then
        total = 0
    end
    if not CONFIG.approver then
        return answer(true)
    end
    local approver = Exports[CONFIG.approver]
    local ok, allowed, reason = pcall(function()
        return approver.modshopApprove(player, model, total, partLines(parts))
    end)
    if not ok then
        Log.warn(("asking %s to approve a mod shop change: %s"):format(CONFIG.approver, tostring(allowed)))
        return answer(false, "The server couldn't check this change.")
    end
    answer(allowed == true, type(reason) == "string" and reason:sub(1, 120) or nil)
end)

-- Typed in the chat, a command reaches the server: open the shop from here.
Commands.register {
    name = CONFIG.command,
    help = "Open the mod shop for the car you drive",
    restricted = CONFIG.restricted or nil,
    run = function(ctx)
        if ctx.source == 0 then
            return Log.warn("/" .. CONFIG.command .. " can only be used by a player")
        end
        Net.toClient(ctx.source, "modshop:open")
    end,
}

if CONFIG.partLogCommand then
    Commands.register {
        name = CONFIG.partLogCommand,
        help = "Log the car's parts and changes to ugc.log. 'stats': log vehicle stat natives. 'check': try a sample of the paints, plates and other extras. 'probe': find guessed tyre and rim size items",
        restricted = CONFIG.restricted or nil,
        params = { { name = "what", type = "string", optional = true } },
        run = function(ctx, args)
            if ctx.source == 0 then
                return Log.warn("/" .. CONFIG.partLogCommand .. " can only be used by a player")
            end
            Net.toClient(ctx.source, "modshop:partlog", args.what or "")
        end,
    }
end

-- The key, or the client's own console.
Events.on("modshop:ask", function(ctx)
    local player = ctx.source
    if CONFIG.restricted and not Permissions.has(player, "command." .. CONFIG.command) then
        Net.toClient(player, "modshop:told", "You may not use the mod shop here.", true)
        return
    end
    Net.toClient(player, "modshop:open")
end)

Events.on("modshop:bought", function(ctx, model, total, parts)
    -- What we emit below for other resources comes back here too, with the
    -- player first: only a client's own message is ours to handle.
    if type(model) ~= "string" then
        return
    end
    if #model > 64 or total < 0 or total > MOST then
        return
    end
    -- A free shop charged nothing, whatever a client claims.
    if CONFIG.pay == "free" then
        total = 0
    end
    local list = partLines(parts)
    Log.info(("player %d bought %d part(s) for %s, $%d: %s"):format(ctx.source, #list, model, total, table.concat(list, ", ")))
    Events.emit("modshop:bought", ctx.source, model, total, list)
end)
