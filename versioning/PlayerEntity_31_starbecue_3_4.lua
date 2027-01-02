require "/scripts/versioningutils.lua"

local oldIdMap = {
	["sbq/flareon"] = "wr/flareon",
	["sbq/vaporeon"] = "wr/vaporeon",
	["sbq/meowscarada"] = "wr/meowscarada",
	["sbq/nickit_anthro"] = "wr/nickit_anthro",
}

function update(diskStore)
	if diskStore.genericScriptStorage and diskStore.genericScriptStorage.starbecue and diskStore.statusController and diskStore.statusController.statusProperties then
		local wr_speciesIdentities = diskStore.genericScriptStorage.starbecue.wr_speciesIdentities or diskStore.statusController.statusProperties.wr_speciesIdentities
		for k, v in pairs(wr_speciesIdentities or {}) do
			local newKey = oldIdMap[k]
			v.species = oldIdMap[v.species] or v.species
			if newKey and not wr_speciesIdentities[newKey] then
				wr_speciesIdentities[newKey] = v
				wr_speciesIdentities[k] = nil
			end
		end
		diskStore.genericScriptStorage.starbecue.wr_speciesIdentities = wr_speciesIdentities
		diskStore.statusController.statusProperties.wr_speciesIdentities = wr_speciesIdentities
	end
	return diskStore
end
