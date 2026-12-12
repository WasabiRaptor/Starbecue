dialogueStepScripts = {}
require"/scripts/actor/SBQ_actor.lua"
require"/scripts/any/SBQ_rewards.lua"
require"/scripts/any/SBQ_vore_main.lua"
require"/scripts/any/SBQ_dialogue.lua"
require"/scripts/any/SBQ_dialogue_scripts.lua"
require"/scripts/actor/SBQ_hunting.lua"

local old = {
	init = init,
	update = update,
	uninit = uninit,
	die = die,
	tenant_graduate = tenant.graduate,
	participateInNewQuests = _ENV.participateInNewQuests,
	setNpcItemSlot = _ENV.setNpcItemSlot,
	refreshHumanoidParameters = refreshHumanoidParameters or (function() end),
}

function _ENV.recruitable.setUniform()
	-- we don't want them overriding the cosmetics we give them
end
function setNpcItemSlot(...)
	old.setNpcItemSlot(...)
	self.sheathedPrimary2 = nil
	self.sheathedAlt2 = nil
end

function init()
	old.init()

	if not self.uniqueId then
		self.uniqueId = sb.makeUuid()
		_ENV.updateUniqueId()
	end
	for _, v in ipairs(storage.sbqCapturedOccupants or {}) do
		sbq.Occupants.queueHudRefresh = true
		local newOccupant = sbq._CapturedOccupant.new(v)
		table.insert(sbq.Occupants.captured, newOccupant)
	end

	-- we have to delay this because the world script contexts don't exist until after init, dumb
	sbq.timer("sbqPreyWarpRequest", 0, function()
		sbq.serverUuid() -- just so it always gets it
		for _, newOccupant in ipairs(sbq.Occupants.captured or {}) do
			if newOccupant.temp then
				-- temp captured occupant, we must ask the server to send the real one to us from wherever it is
				if (newOccupant.serverUUID == sbq.serverUuid()) or newOccupant.npcArgs.npcParam.wasPlayer then
					local function sendRequest()

						local request = {
							preyWorldId = newOccupant.worldId,
							preyUUID = newOccupant.npcArgs.npcParam.scriptConfig.uniqueId,
							preyWasPlayer = newOccupant.npcArgs.npcParam.wasPlayer,

							predUUID = entity.uniqueId(),
							predWorldId = world.id(),
							predName = npc.name(),
							predSpecies = npc.species(),

							position = entity.position(),
						}
						sbq.addRPC(
							world.callScriptContext("starbecue", "universe.sendOwnUniverseMessage", "sbqPreyWarpRequest", request),
							function (response)
								if response then
									if response.npcArgs then
										newOccupant.npcArgs = response.npcArgs
										newOccupant.temp = false
										newOccupant.trySpawn = true
										newOccupant:release()
									elseif response.playerId then
										newOccupant:remove("entityFound")
										newOccupant:insert(response.playerId, true)
									end
								end
							end, function()
								newOccupant:release(true)
							end
						)
					end
					if (world.id() == newOccupant.worldId) then
						sbq.addRPC(world.sendEntityMessage(newOccupant.npcArgs.npcParam.scriptConfig.uniqueId, "sbqGetEntityId"), function(found)
							newOccupant:remove("entityFound")
							newOccupant:insert(found, true)
						end, sendRequest)
					else
						sendRequest()
					end
				end
			else -- if newOccupant.trySpawn then -- NPCs should never hold onto non-temp captured occupants, and should *always* attempt to spawn them
				newOccupant:release()
			end
		end
	end)


	local humanoidConfig = npc.humanoidConfig()
	sbq.humanoidInit()
	if npc.getHumanoidParameter("sbqEnabled") then
		if humanoidConfig.sbqConfig and humanoidConfig.sbqEnabled and not (humanoidConfig.sbqPostloadError or (humanoidConfig.sbqCompatible == false)) then
			sbq.init(humanoidConfig.sbqConfig)
		else
			sbq.uninit("refresh")
		end
	else
		npc.setHumanoidParameter("sbqEnabled", true)
		npc.refreshHumanoidParameters()
	end

	sbq.dialogueTree = sbq.fetchConfigArray(config.getParameter("dialogueTree"))
	for _, script in ipairs((sbq.dialogueTree or {}).dialogueStepScripts or {}) do
		require(script)
	end
	message.setHandler("sbqSetInteracted", function (_,_, id)
		self.interacted = true
		self.board:setEntity("interactionSource", id)
	end)

	message.setHandler("sbqRecruitFollow", function (_,_)
		world.sendEntityMessage(_ENV.recruitable.ownerUuid(), "recruits.requestFollow", entity.uniqueId(), _ENV.recruitable.recruitUuid(), _ENV.recruitable.generateRecruitInfo())
	end)

	message.setHandler("sbqRecruitUnfollow", function (_,_)
		if world.getProperty("ephemeral") then
			_ENV.recruitable.confirmUnfollowBehavior()
		else
			world.sendEntityMessage(_ENV.recruitable.ownerUuid(), "recruits.requestUnfollow", entity.uniqueId(), _ENV.recruitable.recruitUuid())
		end
	end)

	message.setHandler("sbqPromptResponse", function (_,_,...)
		sbq_hunting.promptResponse({...})
	end)

	sbq.randomTimer("huntingCycle", 60, 5 * 60) -- to just, start the timer randomly so every NPC isn't hunting immediately
	sbq.randomTimer("lockDownCycle", 60, 5 * 60) -- to just, start the timer randomly so every NPC isn't hunting immediately
end

function update(dt)
	old.update(dt)
	sbq.update(dt)
	if not sbq.SpeciesScript.active then return end
	if sbq.randomTimer(
		"huntingCycle",
		(sbq.voreConfig.huntingCycleMin or sbq.config.huntingCycleMin) * 60,
		(sbq.voreConfig.huntingCycleMax or sbq.config.huntingCycleMax) * 60
	) then
		sbq_hunting.start()
	end
	if sbq.randomTimer(
			"lockDownCycle",
			(sbq.voreConfig.lockDownCycleMin or sbq.config.lockDownCycleMin) * 60,
			(sbq.voreConfig.lockDownCycleMax or sbq.config.lockDownCycleMax) * 60
		) then
		if sbq.Occupants.checkActiveOccupants() then
			if status.statPositive("sbqLockDown") then
				if (math.random() < (sbq.voreConfig.lockDownClearChance or sbq.config.lockDownClearChance)) then
					sbq.queueAction("lockDownClear", sbq.Occupants.randomActiveOccupant())
				end
			elseif (math.random() < (sbq.settings.read.lockDownChance)) then
				sbq.queueAction("lockDown", sbq.Occupants.randomActiveOccupant())
			end
		end
	end
	if sbq.randomTimer(
		"sendDeeperCycle",
		(sbq.voreConfig.sendDeeperCycleMin or sbq.config.sendDeeperCycleMin) * 60,
		(sbq.voreConfig.sendDeeperCycleMax or sbq.config.sendDeeperCycleMax) * 60
	) then
		sbq.queueAction("sendDeeper", sbq.Occupants.randomActiveOccupant())
	end

end

function uninit()
	old.uninit()
	sbq.uninit(status.resourcePositive("health") and "uninit" or "died")
	storage.sbqCapturedOccupants = sbq.storeCapturedOccupants()
end

function refreshHumanoidParameters()
	old.refreshHumanoidParameters()
	if npc.getHumanoidParameter("sbqEnabled") then
		sbq.refreshHumanoidParameters()
	else
		npc.setHumanoidParameter("sbqEnabled", true)
		sbq.settings:setParameterSettings()
		npc.refreshHumanoidParameters()
	end
end

function interact(args)
	if _ENV.recruitable.isRecruitable() then
		return _ENV.recruitable.generateRecruitInteractAction()
	end
	_ENV.setInteracted(args)
	local prompted = sbq_hunting.prompted[args.sourceId]
	if prompted then
		return prompted
	end
	return sbq.SpeciesScript:interact(args)
end

function tenant.graduate()
	if not sbq.settings.read.npcGraduation then return end
	old.tenant_graduate()
end

function participateInNewQuests()
	return sbq.settings.read.questParticipation and old.participateInNewQuests()
end

function die()
	old.die()
end
