-- The half of the mod shop that decides who may open it, and tells other
-- resources what was bought. Parts change in the player's game (client.lua);
-- others see them on the car without any help (N143).
--
-- With CONFIG.restricted, a player needs command.modshop.
--
-- For other server resources:
--   Events.on("modshop:bought", function(_, player, model, total, parts) end)
-- model is the vehicle's model name, total what was charged (always 0 with
-- CONFIG.pay = "free", the default), parts a list of "Slot: Part" lines.

local MAX_PARTS = 64
local MOST = 10000000      -- a total past this is a lie

Net.expose("modshop:ask", { args = {}, rate = "2/s" })
Net.expose("modshop:bought", { args = { "string", "integer", "table" }, rate = "10/m" })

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
        help = "Write the parts of the car you sit in to ugc.log, and what changed since last time. 'probe': find which guessed tyre and rim size items the game has",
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
    -- The emit at the end of this handler uses the same name and comes back
    -- here with the player id where the model is: only a client's call has a
    -- string model.
    if type(model) ~= "string" then
        return
    end
    if #model > 64 or total < 0 or total > MOST then
        return
    end
    -- A free shop charged nothing, whatever a client claims.
    if CONFIG.pay ~= "cash" then
        total = 0
    end
    local list = {}
    for i, line in ipairs(parts) do
        if i > MAX_PARTS then
            break
        end
        if type(line) == "string" then
            list[#list + 1] = line:sub(1, 96)
        end
    end
    Log.info(("player %d bought %d part(s) for %s, $%d: %s"):format(ctx.source, #list, model, total, table.concat(list, ", ")))
    Events.emit("modshop:bought", ctx.source, model, total, list)
end)
