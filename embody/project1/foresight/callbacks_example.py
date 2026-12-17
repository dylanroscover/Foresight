# foresight callbacks. copy this dat, keep the functions you need, and set the component's Callbacks DAT to your copy.
# python decides (cues, scene changes, logic); per-frame motion belongs in the channels and the texture.
# info is a dict: bpm, beat (1 to 4), bar, phrase_bar (1 to 8), confidence (0 to 1), plus what each function names.

def onBeat(info):
	return

def onBar(info):
	return

def onPhrase(info):
	return

def onEvent(event):
	# a hit at least as big as Smallest Event Called: number, age (seconds), lane (0 low, 1 mid, 2 high), strength, size,
	# novelty, step (its place in the bar, 0 to 15), pan (-1 left to 1 right), length (seconds), open (1 while it sounds).
	# several can come in one frame
	return

def onWarning(info):
	# a big moment is expected on the next phrase start: info['seconds'] and info['beats'] to go
	return

def onConfirmed(info):
	# the warned moment arrived: info['size']
	return

def onCancelled(info):
	# it did not
	return

def onMoment(info):
	# a big moment, warned or not: the music jumped high into its own range, or slammed back after a short break.
	# info['size'], near 1 for the biggest of the song so far
	return

def onDrop(info):
	# the low end (kick, bass) came back after two bars or more without it, the rest of the music held up (and with no
	# beat, the music jumped with it): info['size'] is how long it was out, 0 to 1 over sixteen seconds
	return

def onKick(info):
	# a hit the listener named a kick: info['strength'] is how hard it was, 0 to 1. it is called some 70 ms after the
	# kick sounded unless Delay covers that. onSnare, onHat and onBass are the same for a snare or clap, a hi-hat and
	# a bass note; one sound can be several of them
	return

def onSnare(info):
	return

def onHat(info):
	return

def onBass(info):
	return
