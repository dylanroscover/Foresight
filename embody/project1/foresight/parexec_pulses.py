# pulses and changes on the component's own parameters, passed on to the parts that act on them

# the device menus read touchdesigner's own lists. the link is made here, when the component starts and after every
# refresh, and not kept in the saved file: a menu keeps the list it first read, and a saved file would carry the list
# of one machine's devices
LINKS = {'Inputdevice': "me.op('audiodevin1').par.device", 'Destination': "me.op('audiodevout1').par.device"}

def relink(name):
	p = parent.Foresight.par[name]
	p.menuSource = ''
	p.menuSource = LINKS[name]

def relink_all():
	for name in LINKS:
		relink(name)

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
	elif par.name == 'Refreshinputs':
		op('audiodevin1').par.refresh.pulse()
		run("args[0].module.relink('Inputdevice')", me, delayFrames=2)
	elif par.name == 'Refreshoutputs':
		op('audiodevout1').par.refresh.pulse()
		run("args[0].module.relink('Destination')", me, delayFrames=2)
	return


def onValueChange(par, prev):
	# another track, or the other source, starts from its beginning, heard by a listener that knows nothing yet
	if par.name in ('File', 'Source'):
		restart()
	elif par.name in ('Inputdevice', 'Inputformat', 'Inputrate') and parent.Foresight.par.Source == 'device':
		op('foresight1').par.Reset.pulse()
	return
