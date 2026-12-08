#!/usr/bin/env python3
"""Integração MPRIS descartável: não controla nenhum player real."""
import json
import os
from pathlib import Path
import select
import socket
import subprocess
import sys
import time

ROOT = Path(__file__).resolve().parent.parent
NAME = 'org.mpris.MediaPlayer2.quickshell_music_test'
INTERFACE = 'org.mpris.MediaPlayer2.Player'


# Processo filho: publica um servidor D-Bus de teste com nome exclusivo.
# Todos os métodos só mudam dicionários em memória; não existe áudio real.
def service():
    from gi.repository import Gio, GLib
    props = {
        'PlaybackStatus': GLib.Variant('s', 'Paused'),
        'LoopStatus': GLib.Variant('s', 'None'), 'Rate': GLib.Variant('d', 1.0),
        'Shuffle': GLib.Variant('b', False), 'Volume': GLib.Variant('d', .4),
        'Position': GLib.Variant('x', 12000000), 'MinimumRate': GLib.Variant('d', 1.0),
        'MaximumRate': GLib.Variant('d', 1.0),
        **{key: GLib.Variant('b', True) for key in ['CanControl', 'CanPlay', 'CanPause', 'CanSeek', 'CanGoNext', 'CanGoPrevious']},
        'Metadata': GLib.Variant('a{sv}', {
            'mpris:trackid': GLib.Variant('o', '/test/track1'), 'mpris:length': GLib.Variant('x', 180000000),
            'xesam:title': GLib.Variant('s', 'Teste <capa> & música'),
            'xesam:artist': GLib.Variant('as', ['Tocador simulado'])}),
    }
    # A introspecção XML informa ao cliente quais propriedades podem ser escritas.
    # No D-Bus, posição é microssegundos; Quickshell converte para segundos.
    writable = {'LoopStatus', 'Shuffle', 'Volume', 'Rate'}
    declarations = ''.join(f'<property name="{key}" type="{v.get_type_string()}" access="{"readwrite" if key in writable else "read"}"/>' for key, v in props.items())
    methods = ''.join(f'<method name="{key}"/>' for key in ['PlayPause', 'Play', 'Pause', 'Next', 'Previous'])
    methods += '<method name="SetPosition"><arg type="o" direction="in"/><arg type="x" direction="in"/></method>'
    base = {'Identity': GLib.Variant('s', 'Teste Quickshell'), 'DesktopEntry': GLib.Variant('s', ''),
            'CanQuit': GLib.Variant('b', False), 'CanRaise': GLib.Variant('b', False),
            'HasTrackList': GLib.Variant('b', False), 'SupportedUriSchemes': GLib.Variant('as', []),
            'SupportedMimeTypes': GLib.Variant('as', [])}
    base_xml = ''.join(f'<property name="{key}" type="{v.get_type_string()}" access="read"/>' for key, v in base.items())
    xml = '<node><interface name="'+INTERFACE+'">'+declarations+methods+'<signal name="Seeked"><arg type="x"/></signal></interface>'
    xml += '<interface name="org.mpris.MediaPlayer2">'+base_xml+'</interface></node>'
    info = Gio.DBusNodeInfo.new_for_xml(xml)
    bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
    calls = []

    # Propriedades e sinais reproduzem o contrato MPRIS que um app real publica.
    def changed(key, value):
        props[key] = value
        bus.emit_signal(None, '/org/mpris/MediaPlayer2', 'org.freedesktop.DBus.Properties',
                        'PropertiesChanged', GLib.Variant('(sa{sv}as)', (INTERFACE, {key: value}, [])))

    # Registra as chamadas recebidas para provar a que player os comandos chegaram.
    def call(c, sender, path, interface, name, parameters, invocation):
        calls.append(name)
        if name in ('PlayPause', 'Play', 'Pause'):
            playing = name == 'Play' or (name == 'PlayPause' and props['PlaybackStatus'].unpack() != 'Playing')
            changed('PlaybackStatus', GLib.Variant('s', 'Playing' if playing else 'Paused'))
        elif name == 'SetPosition':
            props['Position'] = GLib.Variant('x', parameters.unpack()[1])
            bus.emit_signal(None, '/org/mpris/MediaPlayer2', INTERFACE, 'Seeked', GLib.Variant('(x)', (parameters.unpack()[1],)))
        invocation.return_value(None)

    def write(c, sender, path, interface, key, value):
        calls.append(key)
        changed(key, value)
        return True

    bus.register_object('/org/mpris/MediaPlayer2', info.interfaces[0], call,
                        lambda c,s,p,i,k: props[k], write)
    bus.register_object('/org/mpris/MediaPlayer2', info.interfaces[1], None,
                        lambda c,s,p,i,k: base[k], None)
    owner = Gio.bus_own_name_on_connection(bus, NAME, Gio.BusNameOwnerFlags.NONE, None, None)
    loop = GLib.MainLoop()

    def receive(*_):
        command = sys.stdin.readline().strip()
        if not command:
            loop.quit(); return False
        if command == 'state':
            print(json.dumps({'calls': calls, 'volume': props['Volume'].unpack(),
                              'position': props['Position'].unpack(), 'shuffle': props['Shuffle'].unpack(),
                              'loop': props['LoopStatus'].unpack(), 'playback': props['PlaybackStatus'].unpack()}), flush=True)
        elif command == 'metadata':
            changed('Metadata', GLib.Variant('a{sv}', {'mpris:trackid': GLib.Variant('o', '/test/track2'),
                    'mpris:length': GLib.Variant('x', 90000000), 'xesam:title': GLib.Variant('s', 'Segunda faixa simulada')}))
        return True
    GLib.io_add_watch(sys.stdin.fileno(), GLib.IO_IN, receive)
    print('READY', flush=True)
    loop.run()


# Comandos externos entram pela mesma interface que bin/hyprmusica usa.
def ipc(*args):
    return subprocess.check_output(['quickshell', 'ipc', '--path', str(ROOT), 'call', 'music', *args], text=True, timeout=4).strip()


# Ironvars publicadas pelo IronbarAdapter. Só verificadas com o Ironbar ativo.
IRONBAR = (Path(os.environ['XDG_RUNTIME_DIR']) / 'ironbar-ipc.sock').is_socket()


def ironvar(name):
    return subprocess.check_output(['ironbar', 'var', 'get', name], text=True, timeout=4).rstrip('\n')


def wait_ironvar(name, check):
    deadline = time.monotonic() + 5
    while time.monotonic() < deadline:
        value = ironvar(name)
        if check(value): return value
        time.sleep(.1)
    raise AssertionError(f'Ironvar {name} ficou em: {value!r}')


def status():
    return json.loads(ipc('status'))


# D-Bus é assíncrono: aguarda a condição com prazo, sem presumir um sleep fixo.
def wait_for(check):
    deadline = time.monotonic() + 5
    while time.monotonic() < deadline:
        value = status()
        if check(value): return value
        time.sleep(.1)
    raise AssertionError('Estado não apareceu: '+json.dumps(value, ensure_ascii=False))


# Processo pai: escolhe SOMENTE o player simulado, verifica comandos/estado
# e restaura a preferência original no finally, inclusive se uma asserção falhar.
def test():
    original = status()
    child = subprocess.Popen([sys.executable, __file__, '--service'], stdin=subprocess.PIPE,
                             stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    stream = None
    bridge = None
    try:
        assert select.select([child.stdout], [], [], 4)[0], 'Player simulado não iniciou'
        assert child.stdout.readline().strip() == 'READY'
        wait_for(lambda s: any(p['playerId'] == NAME for p in s['players']))
        ipc('selectPlayer', NAME)
        value = wait_for(lambda s: s['selected'] == NAME and s['canTogglePlaying'] and 'Teste' in s['title'])
        assert '&lt;capa&gt; &amp;' in value['pill']['text'], value
        if IRONBAR:
            # Label com markup escapado, artista antes da música; tooltip sem escape.
            wait_ironvar('music_label', lambda v: v == 'Tocador simulado - Teste &lt;capa&gt; &amp; música')
            assert 'Teste <capa> & música' in ironvar('music_tooltip')
            assert ironvar('music_visible') == 'true'
        # Assinatura real de eventos, sem consultas periódicas de MPRIS.
        path = Path(os.environ['XDG_RUNTIME_DIR']) / ('hyprmusica-'+os.environ['HYPRLAND_INSTANCE_SIGNATURE'].split('_')[-1]+'.sock')
        stream = socket.socket(socket.AF_UNIX)
        stream.settimeout(3); stream.connect(str(path))
        reader = stream.makefile()
        assert 'Teste' in json.loads(reader.readline())['text']
        ipc('action', 'play-pause', '0')
        wait_for(lambda s: s['selected'] == NAME and s['playing'])
        assert json.loads(reader.readline())['class'] == 'playing'
        if IRONBAR: wait_ironvar('music_state', lambda v: v == 'playing')
        ipc('action', 'play-pause', '0')
        wait_for(lambda s: s['selected'] == NAME and not s['playing'])
        if IRONBAR: wait_ironvar('music_state', lambda v: v == 'paused')
        for action, value in [('next', '0'), ('previous', '0'), ('seek', '60'), ('volume', '.25'), ('shuffle', '0'), ('repeat', '0')]:
            ipc('action', action, value)
        child.stdin.write('state\n'); child.stdin.flush()
        observed = json.loads(child.stdout.readline())
        assert observed['volume'] == .25 and observed['position'] == 60000000, observed
        assert observed['shuffle'] and observed['loop'] == 'Playlist', observed
        for name in ['Play', 'Pause', 'Next', 'Previous', 'SetPosition', 'Volume', 'Shuffle', 'LoopStatus']:
            assert name in observed['calls'], observed
        child.stdin.write('metadata\n'); child.stdin.flush()
        wait_for(lambda s: s['title'] == 'Segunda faixa simulada' and 'Segunda faixa' in s['pill']['text'])
        bridge = subprocess.Popen([sys.executable, str(ROOT / 'scripts/music-waybar.py')], stdout=subprocess.PIPE, text=True)
        assert select.select([bridge.stdout], [], [], 4)[0], 'Pill não recebeu estado inicial'
        assert 'Segunda faixa' in json.loads(bridge.stdout.readline())['text']
        bridge.stdout.close()
        assert bridge.wait(timeout=3) == 0, 'Bridge não encerrou com a Waybar'
        bridge = None
        child.terminate(); child.wait(timeout=3)
        wait_for(lambda s: s['manual'] == '' and all(p['playerId'] != NAME for p in s['players']))
        if IRONBAR: wait_ironvar('music_label', lambda v: 'Teste' not in v)
        print('MPRIS simulado: seleção, pausa/retomada, next/previous, seek, volume, shuffle, repeat, metadados, eventos da pill, desconexão e fim do pipe — OK')
        print('Ironbar: ' + ('label, tooltip, estado e visibilidade — OK' if IRONBAR else 'não verificado, Ironbar inativo'))
    finally:
        if bridge:
            bridge.terminate(); bridge.wait(timeout=3)
        if stream: stream.close()
        if child.poll() is None:
            child.terminate(); child.wait(timeout=3)
        ipc('selectPlayer', original['manual'])
        ipc('close')


if __name__ == '__main__':
    service() if '--service' in sys.argv else test()
