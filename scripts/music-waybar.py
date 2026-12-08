#!/usr/bin/env python3
"""Transporta os eventos JSON do Quickshell para a Waybar, sem modelo MPRIS."""
import json
import os
from pathlib import Path
import select
import socket
import subprocess
import sys

# Caminho independente do diretório de execução da Waybar.
ROOT = Path(__file__).resolve().parent.parent
# A CLI fica em bin/ no repositório e em $out/bin no pacote Nix, dois níveis
# acima de share/hyprmusica.
CLI = next((p for p in (ROOT / "bin/hyprmusica", ROOT.parent.parent / "bin/hyprmusica") if p.exists()),
           Path("hyprmusica"))


# O produtor é o SocketServer em MusicService.qml; este cliente só transforma
# mensagens delimitadas por newline em linhas no stdout esperado pela Waybar.
def watch():
    # Deve usar a MESMA regra de nome do QML: último trecho da assinatura
    # Hyprland. A pasta XDG_RUNTIME_DIR pertence à sessão do usuário.
    signature = os.environ.get('HYPRLAND_INSTANCE_SIGNATURE', '')
    path = Path(os.environ['XDG_RUNTIME_DIR']) / ('hyprmusica-' + signature.split('_')[-1] + '.sock')
    unavailable = False
    while True:
        try:
            # Só inicia se necessário. --no-duplicate evita uma segunda instância.
            if not path.exists():
                subprocess.run([str(CLI), 'ensure'],
                               stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)
            with socket.socket(socket.AF_UNIX) as client:
                # Timeout apenas para conectar. Depois esperamos eventos, sem
                # acordar periodicamente para consultar músicas.
                client.settimeout(2)
                client.connect(str(path))
                client.settimeout(None)
                # Observamos o socket E a ponta de saída. Se a Waybar fechar,
                # POLLERR/HUP permite sair mesmo que a música esteja pausada.
                poll = select.poll()
                poll.register(client, select.POLLIN | select.POLLHUP | select.POLLERR)
                poll.register(sys.stdout.fileno(), select.POLLERR | select.POLLHUP)
                # Socket é um fluxo de bytes: um recv pode trazer meia mensagem
                # ou várias juntas. pending acumula até encontrar uma quebra de linha.
                pending = b''
                while True:
                    events = poll.poll()
                    if any(fd == sys.stdout.fileno() for fd, _ in events):
                        return  # A Waybar fechou o pipe, inclusive sem nova música.
                    chunk = client.recv(16384)
                    if not chunk:
                        break
                    pending += chunk
                    # Limite evita crescimento indefinido em caso de resposta inválida.
                    if len(pending) > 65536:
                        raise ValueError('Resposta excedeu o limite da pill')
                    while b'\n' in pending:
                        line, pending = pending.split(b'\n', 1)
                        # Valida JSON e emite uma linha completa com flush imediato.
                        # Não escapamos markup de novo: o serviço já o fez.
                        payload = json.loads(line)
                        print(json.dumps(payload, ensure_ascii=False), flush=True)
                        unavailable = False
        except BrokenPipeError:
            return
        except (OSError, ValueError, subprocess.SubprocessError):
            pass
        # Publica a indisponibilidade uma única vez por desconexão. Em seguida
        # tenta reconectar; quando voltar, o servidor envia um snapshot inicial.
        if not unavailable:
            try:
                print(json.dumps({'text': '♪ Música indisponível', 'class': 'stopped'}), flush=True)
            except BrokenPipeError:
                return
            unavailable = True
        # Reconexão do transporte, sem consultar players em intervalos.
        poll = select.poll()
        poll.register(sys.stdout.fileno(), select.POLLERR | select.POLLHUP)
        if poll.poll(1000):
            return


if __name__ == '__main__':
    try:
        watch()
    except BrokenPipeError:
        pass
