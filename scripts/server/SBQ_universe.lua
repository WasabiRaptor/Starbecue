
local playerRequests = {}
local clientIdMap = {}
function init()
	local defaultConfig = {
		overrideSettings = {},
		invalidSettings = {}
	}
	root.setConfigurationPath("sbq", sb.jsonMerge(defaultConfig, root.getConfigurationPath("sbq") or {}))


	message.setHandler("sbqPreyWarpRequest", function(_,_, request)
		if request.preyWasPlayer then
			local clientId = clientIdMap[request.preyUUID]
			if clientId and universe.isConnectedClient(clientId) then
				if universe.clientWorld(clientId) ~= request.predWorldId then
					local warpAction = ("%s=%d.%d"):format(request.predWorldId, math.floor(request.position[1]), math.floor(request.position[2]))
					sb.logInfo(warpAction)
					universe.warpClient(clientId, warpAction)
				end
				return universe.sendUniverseMessage(clientId, "sbqPreyWarpRequest", request)
			else
				if playerRequests[request.preyUUID] and not playerRequests[request.preyUUID].promise:finished() then
					-- fail the existing request for this prey
					playerRequests[request.preyUUID].keeper:fail("newRequest")
				end
        		local rpcPromise = sb.makePromise()
				playerRequests[request.preyUUID] = {
					promise = rpcPromise[1],
					keeper = rpcPromise[2],
					request = request,
				}
				return rpcPromise[1]
			end
		end
		return universe.sendWorldMessage(request.preyWorldId, "sbqPreyWarpRequest", request)
	end)
end
function update(dt)

end
function uninit()

end

function acceptConnection(clientId)
	local uuid = universe.uuidForClient(clientId)
	clientIdMap[uuid] = clientId

	local playerRequest = playerRequests[uuid]
	if playerRequest then
		if universe.clientWorld(clientId) ~= playerRequest.request.predWorldId then
			universe.warpClient(clientId, playerRequest.request.predWorldId)
		end
		playerRequest.keeper:chain(universe.sendUniverseMessage(clientId, "sbqPreyWarpRequest", playerRequest.request))
	end
end
function doDisconnection(clientId)
	local uniqueId = universe.uuidForClient(clientId)
	clientIdMap[uniqueId] = nil
	for k, v in pairs(playerRequests) do
		if (v.request.predUUID == uniqueId) and not v.promise:finished() then
			v.keeper:fail("disconnection")
			playerRequests[k] = nil
		end
	end
	-- universe.sendUniverseMessage(clientId, "sbqOnDisconnection", "lol lmao")
	-- local res = universe.sendWorldMessage(worldId, "sbqClientDisconnecting", uniqueId):result()
end
