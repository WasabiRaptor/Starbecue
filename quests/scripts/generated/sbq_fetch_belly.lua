require("/quests/scripts/generated/common.lua")

local isInLocation = false
local isInside = false
local targetLocation 
function onInit()
  questGiverUuid = quest.parameters().questGiver.uniqueId
  targetLocation = "belly" -- config.getParameter("voreLocation")
  objective("fetch"):setCompleteFn(function()
    return hasItems()
  end)
  message.setHandler("sbqQuestRefreshLocation", function(_,_, id, locationData, newOccupantData)
    if newOccupantData and (newOccupantData.predUUID == questGiverUuid) then
      isInside = true
      isInLocation = targetLocation == newOccupantData.location
    else
      isInLocation = false
      isInside = false
    end
  end)
end

function onUpdate(dt)
  -- Using objective completion as a sort of state machine
  if not objective("enter"):isComplete() then
    if isInLocation then
      onEnter()
    end
  -- The complete function above will take care of the fetch objective
  elseif not objective("exit"):isComplete() then
    if not isInside then
      onExit()
    end
  end
end


function onEnter()
  if objective("enter"):isComplete() then return end
  -- Give the player the items they find inside
  giveFetchedItems()
  -- Highlight the items if they get dropped
  setIndicators({config.getParameter("fetchList")})
  objective("enter"):complete()
end

function onExit()
  if objective("exit"):isComplete() then return end
  -- Indicators should auto-hide when the blue question mark appears
  objective("exit"):complete()
end

function giveFetchedItems()
  for _,item in pairs(fetchList()) do
    player.giveItem(item)
  end
end

function hasItems()
  for _,item in pairs(fetchList()) do
    if not player.hasItem(item) then
      return false
    end
  end
  return true
end

-- Vanilla fetch.lua uses this so the same script can handle multiple different quest templates.
function fetchList()
  local paramName = config.getParameter("fetchList")
  if not paramName then return true end
  return quest.parameters()[paramName].items or {}
end

function conditionsMet()
  return allObjectivesComplete()
end
