function init()
	sbqWorldRefreshOverrideSettings()
	message.setHandler("sbqWorldRefreshOverrideSettings", sbqWorldRefreshOverrideSettings)

	message.setHandler("sbqPreyWarpRequest", function(_,_, request)
		return world.sendEntityMessage(request.preyUUID, "sbqPreyWarpRequest", request)
	end)
end
function update(dt)

end
function preUninit()
end
function uninit()

end

local clientIdMap = {}

function addClient(clientId, isLocal)
	local uuid = universe.uuidForClient(clientId)
	clientIdMap[uuid] = clientId

end

function removeClient(clientId, reason)
	local uuid = universe.uuidForClient(clientId)
	local entityMethods = world.entity(world.loadUniqueEntity(uuid))
	if not entityMethods then return end
	local occupantStorage = entityMethods:statusProperty("sbqOccupantStorage")
	local occupants = entityMethods:statusProperty("sbqOccupants")
	if reason == "" then -- disconnected
		if occupantStorage then
			world.sendEntityMessage(occupantStorage.content.predUUID, "sbqCaptureOccupant", uuid, true)
		end
	elseif reason:find("^WarpingPlayer:") then
		for _, v in ipairs(occupants or {}) do
			world.sendEntityMessage(v.uniqueId, "sbqAwaitPreyWarpRequest", entityMethods:species())
		end
	end
	
	-- I could be sending data through on disconnection, but I don't want to risk it.

	-- local package = {

	-- }
	-- universe.sendUniverseMessage(clientId, "sbqOnRemoveClient", package)
end

local function loadVersioned(a, jsonVersion)
	a = a or {}
	if not (a.id and a.version and a.content) then
		a = {
			id = jsonVersion,
			version = 0,
			content = a or {}
		}
	end
	return root.loadVersionedJson(a, jsonVersion)
end


function sbqWorldRefreshOverrideSettings()
	local worldOverrideSettings = loadVersioned(world.getProperty("sbqOverrideSettings"), "sbqOverrideSettings")
	local serverOverrideSettings = loadVersioned(root.getConfigurationPath("sbq.overrideSettings"), "sbqOverrideSettings")
	world.setProperty("sbqOverrideSettings_player", sb.jsonMerge(
		sb.jsonMerge(
			sb.jsonMerge(
				worldOverrideSettings.any or {},
				worldOverrideSettings.player or {}
			),
			serverOverrideSettings.any or {}
		),
		serverOverrideSettings.player or {}
	))
	world.setProperty("sbqOverrideSettings_npc", sb.jsonMerge(
		sb.jsonMerge(
			sb.jsonMerge(
				worldOverrideSettings.any or {},
				worldOverrideSettings.npc or {}
			),
			serverOverrideSettings.any or {}
		),
		serverOverrideSettings.npc or {}
	))
	world.setProperty("sbqOverrideSettings_monster", sb.jsonMerge(
		sb.jsonMerge(
			sb.jsonMerge(
				worldOverrideSettings.any or {},
				worldOverrideSettings.monster or {}
			),
			serverOverrideSettings.any or {}
		),
		serverOverrideSettings.monster or {}
	))
	world.setProperty("sbqOverrideSettings_object", sb.jsonMerge(
		sb.jsonMerge(
			sb.jsonMerge(
				worldOverrideSettings.any or {},
				worldOverrideSettings.object or {}
			),
			serverOverrideSettings.any or {}
		),
		serverOverrideSettings.object or {}
	))
	world.setProperty("sbqOverrideSettings_vehicle", sb.jsonMerge(
		sb.jsonMerge(
			sb.jsonMerge(
				worldOverrideSettings.any or {},
				worldOverrideSettings.vehicle or {}
			),
			serverOverrideSettings.any or {}
		),
		serverOverrideSettings.vehicle or {}
	))
	world.setProperty("sbqOverrideSettings_any", sb.jsonMerge(
		worldOverrideSettings.any or {},
		serverOverrideSettings.any or {}
	))

	local worldInvalidSettings = loadVersioned(world.getProperty("sbqInvalidSettings"), "sbqInvalidSettings")
	local serverInvalidSettings = loadVersioned(root.getConfigurationPath("sbq.invalidSettings"), "sbqInvalidSettings")
	world.setProperty("sbqInvalidSettings_player", sb.jsonMerge(
		sb.jsonMerge(
			sb.jsonMerge(
				worldInvalidSettings.any or {},
				worldInvalidSettings.player or {}
			),
			serverInvalidSettings.any or {}
		),
		serverInvalidSettings.player or {}
	))
	world.setProperty("sbqInvalidSettings_npc", sb.jsonMerge(
		sb.jsonMerge(
			sb.jsonMerge(
				worldInvalidSettings.any or {},
				worldInvalidSettings.npc or {}
			),
			serverInvalidSettings.any or {}
		),
		serverInvalidSettings.npc or {}
	))
	world.setProperty("sbqInvalidSettings_monster", sb.jsonMerge(
		sb.jsonMerge(
			sb.jsonMerge(
				worldInvalidSettings.any or {},
				worldInvalidSettings.monster or {}
			),
			serverInvalidSettings.any or {}
		),
		serverInvalidSettings.monster or {}
	))
	world.setProperty("sbqInvalidSettings_object", sb.jsonMerge(
		sb.jsonMerge(
			sb.jsonMerge(
				worldInvalidSettings.any or {},
				worldInvalidSettings.object or {}
			),
			serverInvalidSettings.any or {}
		),
		serverInvalidSettings.object or {}
	))
	world.setProperty("sbqInvalidSettings_vehicle", sb.jsonMerge(
		sb.jsonMerge(
			sb.jsonMerge(
				worldInvalidSettings.any or {},
				worldInvalidSettings.vehicle or {}
			),
			serverInvalidSettings.any or {}
		),
		serverInvalidSettings.vehicle or {}
	))
	world.setProperty("sbqInvalidSettings_any", sb.jsonMerge(
		worldInvalidSettings.any or {},
		serverInvalidSettings.any or {}
	))

end

