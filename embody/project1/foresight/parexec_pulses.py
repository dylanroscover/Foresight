# pulses and changes on the component's own parameters, passed on to the parts that act on them
import os

# the device menus read touchdesigner's own lists, the track menu the tracks folder. the links are made here, when the
# component starts and after every refresh, and not kept in the saved file: a menu keeps the list it first read, and a
# saved file would carry the list of one machine's devices and paths
LINKS = {'Inputdevice': "me.op('audiodevin1').par.device", 'Destination': "me.op('audiodevout1').par.device",
         'Track': "tdu.TableMenu(me.op('folder_tracks'), nameCol='path', labelCol='name')"}

def relink(name):
	p = parent.Foresight.par[name]
	p.menuSource = ''
	p.menuSource = LINKS[name]

def relink_all():
	for name in LINKS:
		relink(name)

def install():
	"""a released component carries its operator file (see pre_release). in a project that does not have it yet, a new
	project or a new machine, the file is written where Plugin points, the tracks folder is made, and the operator
	loads it. where they are there already, and in this repo's own project, nothing happens"""
	c = parent.Foresight
	carried = c.vfs.find(pattern='ForesightTOP.dll')
	if not carried:
		return
	here = lambda path: path if os.path.isabs(path) else project.folder + '/' + path
	plugin, tracks = c.par.Plugin.eval(), c.par.Folder.eval()
	if tracks and not os.path.isdir(here(tracks)):
		os.makedirs(here(tracks))
		op('folder_tracks').par.refreshpulse.pulse()      # it looked before the folder was there
	if plugin and not os.path.exists(here(plugin)):
		os.makedirs(os.path.dirname(here(plugin)), exist_ok=True)
		with open(here(plugin), 'wb') as f:
			f.write(carried[0].byteArray)
		# the operator looked for its file before it was there: have it look again
		op('foresight1').par.unloadplugin = 1
		run("args[0].par.unloadplugin = 0", op('foresight1'), delayFrames=2)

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
