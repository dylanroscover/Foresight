# the channels that mark something happening, passed on to the Callbacks DAT (foresight_ext)

def onValueChange(channel, sampleIndex, val, prev):
	parent.Foresight.ext.Foresight.onChannel(channel.name, val, prev)
	return
