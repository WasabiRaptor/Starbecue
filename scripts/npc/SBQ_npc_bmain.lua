---@diagnostic disable: undefined-global
sbq = {}
require "/scripts/any/SBQ_override_dummies.lua"
require "/scripts/actor/SBQ_actor.lua"
require "/scripts/any/SBQ_settings.lua"

require "/scripts/humanoid/SBQ_humanoid.lua"
require "/scripts/any/SBQ_RPC_handling.lua"
require "/scripts/any/SBQ_util.lua"

local old = {
	init = init,
	update = update,
	uninit = uninit,
	tenant_setNpcType = tenant.setNpcType,
	recruitable_generateRecruitInfo = recruitable.generateRecruitInfo,
	preservedStorage = preservedStorage or function () return {} end
}

function sbqSettingsConfig()
	return config.getParameter("sbqSettingsConfig") or {
		hideBehaviorSettings = true,
		hidePredSettings = true,
		hideUpgrades = true,
		hideStripping = true,
	}
end

local occupantData
function init()
	old.init()

	sbq.targetPosition = npc.aimPosition
	sbq.loungingIn = npc.loungingIn
	sbq.resetLounging = npc.resetLounging
	sbq.species = npc.species
	sbq.gender = npc.gender
	sbq.humanoidIdentity = npc.humanoidIdentity
	sbq.setHumanoidIdentity = npc.setHumanoidIdentity
	sbq.humanoid = npc

	sbq.getItemSlot = npc.getItemSlot
	sbq.setItemSlot = npc.setItemSlot

	sbq.say = npc.say
	sbq.sayPortrait = npc.sayPortrait
	sbq.setLoungeControlHeld = npc.setLoungeControlHeld
	sbq.isLoungeControlHeld = npc.isLoungeControlHeld

	sbq.serverUuid = function() 
		local res = world.callScriptContext("starbecue", "universe.serverUuid")
		sbq.serverUUID = function() return res end
		return res
	end
	sbq.worldId = world.id

	sbq.config = root.assetJson("/sbq.config")
	sbq.pronouns = root.assetJson("/sbqPronouns.config")

	local speciesConfig = root.speciesConfig(npc.species())
	local humanoidConfig = npc.humanoidConfig()
	sbq.settings = sbq._Settings.new(
		sb.jsonMerge(
			sb.jsonMerge(
				speciesConfig.sbqSettingsConfig or {},
				humanoidConfig.sbqSettingsConfig or {}
			),
			sbqSettingsConfig()
		),
		storage.sbqSettings or config.getParameter("sbqSettings"),
		entity.entityType()
	)
	sbq.settings:setParameterSettings()
	sbq.settings:setMessageHandlers()

	sbq.upgrades = sbq._Upgrades.new(storage.sbqUpgrades or config.getParameter("sbqUpgrades"))
	sbq.upgrades:setMessageHandlers()

	sbq.upgrades:apply(sbq.settings)
	if not sbq.upgrades.storedUpgrades.candyBonus then
		for i = 1, math.floor(math.max(npc.level(), 1)) do
			sbq.upgrades:setTiered("candyBonus", i, 1)
		end
	end
	sbq.settings:setPublicSettings()
	sbq.settings:setStatSettings()

	if not storage.sbqRandomizedSettings then
		sbq.settings:randomize(config.getParameter("sbqRandomizeSettings"), npc.seed())
	end

	if not sbq.init then
		sbq.humanoidInit()
	end
	message.setHandler("sbqConvertNPC", function(_, _)
		local convertType = config.getParameter("sbqConvertType")
		if convertType then
			sbq.tenant_setNpcType(convertType)
		end
	end)
	message.setHandler("sbqUpdateCosmeticSlot", function(_, _, slot, item)
		setNpcItemSlot(slot, item)
		tenant.backup()
	end)
	message.setHandler("sbqHideDeathParticles", function()
		npc.setDeathParticleBurst()
	end)
	message.setHandler("sbqCapture", function (_,_, id, name)
		if not sbq.settings:get("allowStealing") then return {reason = "noSteal"} end

		tenant.backup()
		if storage.respawner and entity.uniqueId() then
			local entityId = world.loadUniqueEntity(storage.respawner)
			if entityId and world.entityExists(entityId) then
				world.callScriptedEntity(entityId, "tenantStolen", entity.uniqueId(), id, name)
			end
		end

		tenant.despawn(false)

		local npcArgs = {
			npcType = npc.npcType(),
			npcLevel = npc.level(),
			npcSeed = npc.seed(),
			npcSpecies = sbq.species(),
			npcParam = {
				identity = npc.humanoidIdentity(),
				humanoidParameters = npc.getHumanoidParameters(),
				scriptConfig = {
					uniqueId = entity.uniqueId(),
					initialStorage = preservedStorage(),
				},
				statusControllerSettings = {
					statusProperties = {
						sbqPronouns = status.statusProperty("sbqPronouns"),
					},
				},
			},
		}
		return {
			npcArgs = npcArgs
		}
	end)
	message.setHandler("sbqRefreshLocationData", function(_, _, id, locationData, newOccupantData)
		occupantData = newOccupantData
		sbq.setCurrentLocationData(id, locationData, occupantData)
	end)

	occupantData = status.statusProperty("sbqOccupantStorage")
	if occupantData then
		occupantData = root.loadVersionedJson(occupantData, "sbqOccupantStorage")
	end

	message.setHandler("sbqAwaitPreyWarpRequest", function(_,_)
	end)

	message.setHandler("sbqPreyWarpRequest", function(_,_, request)
		if not sbq.settings:get("allowStealing") then return {reason = "noSteal"} end
		if status.statPositive("sbqIsPrey") and sbq.loungingIn() then
			return {
				reason = "alreadyPrey"
			}
		end
		tenant.backup()
		if storage.respawner and entity.uniqueId() then
			local entityId = world.loadUniqueEntity(storage.respawner)
			if entityId and world.entityExists(entityId) then
				world.callScriptedEntity(entityId, "tenantStolen", entity.uniqueId(), request.predUUID, request.predName)
			end
		end

		tenant.despawn(false)

		local ps = preservedStorage()
		if sbq.storeCapturedOccupants then
			ps.sbqCapturedOccupants = sbq.storeCapturedOccupants("preyWarpRequest")
			for _, occupant in ipairs(ps.sbqCapturedOccupants or {}) do
				if occupant.content.temp then
					local response = world.sendEntityMessage(occupant.content.npcArgs.npcParam.scriptConfig.uniqueId, "sbqPreyWarpRequest", request):result()
					if response and response.npcArgs then
						occupant.content.npcArgs = response.npcArgs
						occupant.content.temp = false
						occupant.content.trySpawn = true
					end
				end
			end
		end

		local npcArgs = {
			npcType = npc.npcType(),
			npcLevel = npc.level(),
			npcSeed = npc.seed(),
			npcSpecies = sbq.species(),
			npcParam = {
				identity = npc.humanoidIdentity(),
				humanoidParameters = npc.getHumanoidParameters(),
				scriptConfig = {
					uniqueId = entity.uniqueId(),
					initialStorage = ps,
				},
				statusControllerSettings = {
					statusProperties = {
						sbqPronouns = status.statusProperty("sbqPronouns"),
					},
				},
			},
		}
		return {
			npcArgs = npcArgs
		}
	end)

	if storage.sbq_originalRespawner and storage.sbq_originalWorldId and (storage.sbq_originalWorldId == world.id()) then
		sbq.timer("tenantRestored", 1, function() 
			local entityId = world.loadUniqueEntity(storage.sbq_originalRespawner)
			if entityId and world.entityExists(entityId) then
				world.callScriptedEntity(entityId, "tenantRestored", entity.uniqueId())
			end
		end)
	end
end

function update(dt)
	sbq.checkRPCsFinished(dt)
	sbq.checkTimers(dt)
	if status.statPositive("sbqIsPrey") then
		sbq.struggleBehavior(dt)
	end

	old.update(dt)

end
function uninit()
	old.uninit()
	storage.sbqSettings = sbq.settings:save()
	storage.sbqUpgrades = sbq.upgrades:save()
end

function preservedStorage()
	local ps = old.preservedStorage()
	ps.sbqSettings = sbq.settings:save()
	ps.sbqUpgrades = sbq.upgrades:save()
	ps.sbqConvertRoll = true
	ps.sbqRandomizedSettings = storage.sbqRandomizedSettings
	ps.wr_speciesIdentities = storage.wr_speciesIdentities
	ps.wr_originalIdentity = storage.wr_originalIdentity
	ps.sbq_originalRespawner = storage.respawner or storage.sbq_originalRespawner
	ps.sbq_originalWorldId = ((storage.respawner ~= nil) and world.id()) or storage.sbq_originalWorldId
	return ps
end

function sbq.tenant_setNpcType(npcType)
	if npc.npcType() == npcType then return end

	npc.resetLounging()

	-- how vanilla does it is dumb so we're going to do it better and preserve the uuid because why the fuck wouldn't you
	-- Changing the tenant's npc type consists of:
	-- 1. Spawning a stagehand with the NPC data we want to preserve, inculding the new uuid
	-- 3. despawning ourself
	-- 3. the stagehand spawns the new NPC and updates the colonydeed with the new npc's npcType then despawns
	-- This is done to turn villagers into crewmembers.

	-- Preserve head item slots, even if they haven't changed from the default:
	storage.itemSlots = storage.itemSlots or {}
	if not storage.itemSlots.headCosmetic and not storage.itemSlots.headCosmetic then
		storage.itemSlots.headCosmetic = npc.getItemSlot("headCosmetic")
	end
	if not storage.itemSlots.head then
		storage.itemSlots.head = npc.getItemSlot("head")
	end
	storage.itemSlots.primary = nil
	storage.itemSlots.alt = nil

	local uuid = config.getParameter("sbqOverrideUniqueId") or config.getParameter("uniqueId") or entity.uniqueId()
	local parameters = {
		species = npc.species(),
		type = npcType,
		level = npc.level(),
		seed = npc.seed(),
		overrides = {
			identity = npc.humanoidIdentity(),
			scriptConfig = {
				crew = config.getParameter("crew"),
				ownerUuid = recruitable.ownerUuid(),
				podUuid = recruitable.recruitUuid(),
				sbqConvertType = npc.npcType(),
				personality = personality(),
				initialStorage = preservedStorage(),
				uniqueId = uuid,
				sbqOverrideUniqueId = uuid
			},
			scale = mcontroller.scale(),
		},
		storage = storage
	}
	world.spawnStagehand(entity.position(), "sbqReplaceNPC", parameters)

	-- if storage.respawner then
	-- 	local spawnerId = world.loadUniqueEntity(storage.respawner)
	-- 	assert(spawnerId and world.entityExists(spawnerId))
	-- 	world.callScriptedEntity(spawnerId, "replaceTenant", uuid, {replacing = true})
	-- end

	function die()
	end

	tenant.despawn(false)
end

tenant.setNpcType = sbq.tenant_setNpcType

function recruitable.generateRecruitInfo()
	local recruitInfo = old.recruitable_generateRecruitInfo()
	recruitInfo.config.parameters.scriptConfig.sbqOverrideUniqueId = entity.uniqueId()
	recruitInfo.config.parameters.scriptConfig.sbqSettings = storage.sbqSettings
	recruitInfo.config.parameters.scriptConfig.sbqUpgrades = storage.sbqUpgrades
	return recruitInfo
end

function sbq.parentEntity()
	return _ENV.recruitable.ownerUuid() or storage.respawner, _ENV.recruitable.recruitUuid(),
		_ENV.recruitable.isFollowing()
end
