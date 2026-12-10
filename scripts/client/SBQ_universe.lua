function init()
    message.setHandler("sbqOnDisconnection", function(_,_, msg)
        sb.logInfo(msg)
    end)
    message.setHandler("sbqOnRemoveClient", function(_,_, msg)
        sb.logInfo(msg)
    end)
end

function update()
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
