"""Foresight for Python: the listener's values, the events since you last looked, and callbacks.
Python decides (cues, scene changes, logic). Per-frame motion belongs in the channels and the texture."""
from typing import Any, Dict, List


class ForesightExt:
	def __init__(self, ownerComp: COMP) -> None:
		self.ownerComp = ownerComp
		self._lastEvent = 0
		# a moment after the component starts: a released component writes out the files it carries, and the menus are
		# linked to this machine's devices and tracks (see parexec_pulses)
		run("d = args[0].op('parexec_pulses'); d and (d.module.install(), d.module.relink_all())", ownerComp, delayFrames=30)

	def Value(self, name: str) -> float:
		"""Any channel by name, for example Value('tension')."""
		ch = self.ownerComp.op('null_chans')[name]
		if ch is None:
			raise KeyError("Foresight has no channel named '%s'" % name)
		return float(ch)

	@property
	def Bpm(self) -> float:
		return self.Value('bpm')

	@property
	def Tension(self) -> float:
		return self.Value('tension')

	@property
	def Confidence(self) -> float:
		return self.Value('confidence')

	@property
	def Warning(self) -> bool:
		"""True while a big moment is expected on the next phrase start."""
		return self.Value('warning') > 0

	def ToNext(self, what: str = 'beat') -> float:
		"""Beats until the next 'beat', 'bar' or 'phrase' starts, as the clock expects it; 0 while there is no tempo.
		Also 'kick', 'snare', 'hat' or 'bass': beats until the next one expected from the last four bars, -1 when none is."""
		ch = self.ownerComp.op('null_chans')
		beats = float(ch['bpm']) / 60.0
		if what == 'beat':
			return float(ch['beat_next']) * beats
		if what == 'bar':
			return float(ch['beat_next']) * beats + (4 - int(ch['beat_in_bar'])) if int(ch['beat_in_bar']) else 0.0
		if what == 'phrase':
			return float(ch['phrase_next']) * beats
		if what in ('kick', 'snare', 'hat', 'bass'):
			seconds = float(ch[what + '_next'])
			return seconds * beats if seconds >= 0 else -1.0
		raise ValueError("ToNext takes 'beat', 'bar', 'phrase', 'kick', 'snare', 'hat' or 'bass', not %r" % what)

	def Events(self, since: int = 0) -> List[Dict[str, float]]:
		"""The events shown after number 'since', oldest first. Pass the last 'number' you saw next time and none
		are skipped, as long as you look before 128 newer ones have come."""
		table = self.ownerComp.op('info_events')
		names = [c.val for c in table.row(0)]
		out = []
		for r in range(1, table.numRows):
			if float(table[r, 0]) <= since:
				break
			out.append({n: float(table[r, i]) for i, n in enumerate(names)})
		out.reverse()
		return out

	def onChannel(self, name: str, val: float, prev: float) -> None:
		"""Called by chopexec_callbacks when one of the watched channels changes: passes it on to the Callbacks DAT."""
		dat = self.ownerComp.par.Callbacks.eval()
		if dat is None:
			return
		mod = dat.module
		if name == 'events':
			if val < prev:      # the listener was reset: the numbers start again
				self._lastEvent = 0
			smallest = self.ownerComp.par.Minsize.eval()
			for event in self.Events(self._lastEvent):
				self._lastEvent = int(event['number'])
				if event['size'] >= smallest:
					self._call(mod, 'onEvent', event)
		elif val > 0:
			info = self._clock()
			if name == 'beat':
				self._call(mod, 'onBeat', info)
				if info['beat'] == 1:
					self._call(mod, 'onBar', info)
					if info['phrase_bar'] == 1:
						self._call(mod, 'onPhrase', info)
			elif name == 'warning':
				self._call(mod, 'onWarning', dict(info, seconds=self.Value('warning_next'), beats=self.Value('warning_next') * info['bpm'] / 60.0))
			elif name == 'confirmed':
				self._call(mod, 'onConfirmed', dict(info, size=val))
			elif name == 'cancelled':
				self._call(mod, 'onCancelled', info)
			elif name == 'moment':
				self._call(mod, 'onMoment', dict(info, size=val))
			elif name == 'drop':
				self._call(mod, 'onDrop', dict(info, size=val))
			elif name in ('kick', 'snare', 'hat', 'bass'):
				self._call(mod, 'on' + name.capitalize(), dict(info, strength=val))

	def _clock(self) -> Dict[str, float]:
		ch = self.ownerComp.op('null_chans')
		return {'bpm': float(ch['bpm']), 'beat': int(ch['beat_in_bar']), 'bar': int(ch['bar']), 'phrase_bar': int(ch['phrase_bar']), 'confidence': float(ch['confidence'])}

	def _call(self, mod: Any, name: str, arg: Dict[str, float]) -> None:
		fn = getattr(mod, name, None)
		if callable(fn):
			fn(arg)      # an error in the callback shows on chopexec_callbacks, where it was called from
