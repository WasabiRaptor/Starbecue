function init()
	message.setHandler("sbqPreyWarpRequest", function(_,_, request)
		return world.sendEntityMessage(request.preyUUID, "sbqPreyWarpRequest", request)
	end)
end
function update(dt)

end
function uninit()

end
