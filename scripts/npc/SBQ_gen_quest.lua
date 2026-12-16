
function sbq.generateQuest(questName)
	if self.quest:hasRole() then
		self.isGeneratingQuest = false
		return false
	end
	-- fuck you starbound with not having a built in thingy to tell an NPC to do a quest

	self.isGeneratingQuest = true

	local arc = sbq.generateNewArc(questName)
	if not arc then
		return false
	end

	self.isGeneratingQuest = false

	local position = entity.position()
	world.spawnStagehand(position, "questmanager", {
		uniqueId = arc.questArc.stagehandUniqueId,
		quest = {
			arc = storeQuestArcDescriptor(arc.questArc),
			participants = arc.participants
			},
		plugins = arc.managerPlugins
		})
	return true
end

function sbq.generateNewArc(questName)
  if not self.questGenerator then
    self.questGenerator = QuestGenerator.new()
  end
  self.questGenerator.debug = true or self.debug or false
  self.questGenerator.abortQuestCallback = tooManyQuestsNearby
  return sbq.QuestGenerator.generateStep(self.questGenerator,  questName)
end

sbq.QuestGenerator = {}
function sbq.QuestGenerator:generateStep(questName)
  return self:timeFunction("during generation step", function ()
    if self._context then
      -- Check the entities the planner is using are still around. If not, the
      -- plan it's currently creating has to be thrown away.
      self._context:clearDeadEntities()
      if not self._context:validateUsedEntities() then
        self._context:clearUsedEntities()
        self.coroutine = nil
      end
    end

    if self.coroutine == nil or coroutine.status(self.coroutine) == "dead" then
      self.coroutine = coroutine.create(function () return self:generate(sbq.QuestGenerator.chooseFinalQuest(self,questName)) end)
    end

    local status, result = coroutine.resume(self.coroutine)
    if not status then
      sb.logInfo("Quest generator broke: %s", result)
      return nil
    end
    return result
  end)
end
function sbq.QuestGenerator:chooseFinalQuest(questName)
  local ends = self:questPool().ends
  if #ends == 0 then return nil end
  return self:questPool().quests[questName]
end
