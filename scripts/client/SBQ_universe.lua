local entityId
local warpRequests = {}
function init()
    message.setHandler("sbqOnDisconnection", function(_,_, msg)
        sb.logInfo(msg)
    end)
    message.setHandler("sbqOnRemoveClient", function(_,_, msg)
        sb.logInfo(msg)
    end)

    message.setHandler("sbqPreyWarpRequest", function(_,_, request)
        if warpRequests[request.preyUUID] and not warpRequests[request.preyUUID].promise:finished() then
            warpRequests[request.preyUUID].keeper:fail("newRequest")
        end
        local res = universe.sendMainWorldMessage("sbqPreyWarpRequest", request):result()
        if red and res.reason then
            return res
        end

        local rpcPromise = sb.makePromise()
        warpRequests[request.preyUUID] = {
            promise = rpcPromise[1],
            keeper = rpcPromise[2],
            request = request,
        }

        return rpcPromise[1]
    end)

end

function update()
    if not universe.isConnected() then return end
    if not universe.isInWorld() then return end
    for k, v in pairs(warpRequests) do
        if universe.mainWorldId() == v.request.predWorldId then
            v.keeper:chain(universe.sendMainWorldMessage("sbqPreyWarpRequest", v.request))
            warpRequests[k] = nil
        end
    end
end

function uninit()
end

function clientCustomWorldLoaded(name, worldId)
end

function shipWorldLoaded(worldId)
end

function serverWorldLoaded(worldId)
end

function subWorldRejected(subWorldId)
end
