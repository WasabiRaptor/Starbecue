local entityId
local warpRequest
function init()
    message.setHandler("sbqOnDisconnection", function(_,_, msg)
        sb.logInfo(msg)
    end)
    message.setHandler("sbqOnRemoveClient", function(_,_, msg)
        sb.logInfo(msg)
    end)

    message.setHandler("sbqPlayerPreyWarpRequest", function(_,_, request)
        if warpRequest then
            warpRequest.keeper:fail("newRequest")
        end
        local rpcPromise = sb.makePromise()
        warpRequest = {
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
    if warpRequest then
        if universe.mainWorldId() == warpRequest.request.predWorldId then
            warpRequest.keeper:fulfill({
                playerId = universe.callMainWorldScriptContext("starbecue", "world.mainPlayer")
            })
            warpRequest = nil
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
