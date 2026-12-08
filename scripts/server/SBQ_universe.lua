
function init()
	local defaultConfig = {
		overrideSettings = {},
		invalidSettings = {}
	}
	root.setConfigurationPath("sbq", sb.jsonMerge(defaultConfig, root.getConfigurationPath("sbq") or {}))


	message.setHandler("sbqPreyWarpRequest", function(_,_, request)
		return universe.sendWorldMessage(request.preyWorldId, "sbqPreyWarpRequest", request)
	end)
	message.setHandler("sbqSpawnNPC", function(_,_, world, ...)
		return universe.sendWorldMessage(world, "sbqSpawnNPC", ...)
	end)
end
function update(dt)

end
function uninit()

end

function acceptConnection(clientId)

end
function doDisconnection(clientId)

end
