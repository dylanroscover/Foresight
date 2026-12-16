# pulses and changes on the component's own parameters, passed on to the parts that act on them

def restart():
	op('audiofilein1').par.cuepulse.pulse()
	op('foresight1').par.Reset.pulse()
	if not parent.Foresight.par.Play:
		# a paused player still lets a few milliseconds through as it jumps: forget those too
		run("op('foresight1').par.Reset.pulse()", fromOP=me, delayFrames=3)


def onPulse(par):
	listener = op('foresight1')
	if par.name in ('Tapbar', 'Tapphrase'):
		getattr(listener.par, par.name).pulse()
	elif par.name == 'Reset':
		listener.par.Reset.pulse()
	elif par.name == 'Restart':
		restart()
	elif par.name == 'Openpanel':
		op('window_panel').par.winopen.pulse()
	return


def onValueChange(par, prev):
	# another track, or the other source, starts from its beginning, heard by a listener that knows nothing yet
	if par.name in ('File', 'Source'):
		restart()
	return
