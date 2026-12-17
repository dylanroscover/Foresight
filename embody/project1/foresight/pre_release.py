# release hook: embody runs this on a staged copy when the component is exported as a .tox, so the project's own
# component is not changed. the released component carries its operator file, looks for it and for its tracks in a
# foresight folder beside the project it is dropped into (install in parexec_pulses writes them there), starts with no
# track and every setting at its default, and holds nothing of the session or the machine it was made on
import os
c = parent()
plugin = c.par.Plugin.eval()
with open(plugin if os.path.isabs(plugin) else project.folder + '/' + plugin, 'rb') as f:
	# from its bytes: a file added by its path would carry that path
	c.vfs.addByteArray(f.read(), 'ForesightTOP.dll')
for p in c.customPars:
	if p.mode == ParMode.CONSTANT and not p.readOnly and not p.isPulse:
		p.val = p.default
for name, value in (('Plugin', 'foresight/ForesightTOP.dll'), ('Folder', 'foresight/tracks'), ('File', '')):
	p = c.par[name]
	p.default = value
	p.val = value
# a session may have the sound in or out switched off
for name in ('audiodevin1', 'audiodevout1'):
	c.op(name).bypass = False
# a menu keeps the list it first read: this machine's devices and track paths. relink_all reads them again on start
for name in ('Inputdevice', 'Destination'):
	p = c.par[name]
	p.menuSource = ''
	p.menuNames = p.menuLabels = ['default']
	p.val = 'default'
c.par.Track.menuSource = ''
c.par.Track.menuNames = c.par.Track.menuLabels = []
