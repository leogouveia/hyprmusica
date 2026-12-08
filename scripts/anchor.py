#!/usr/bin/env python3
"""Localiza o clique na Waybar em coordenadas lógicas do monitor."""
import json
import subprocess


# Consulta somente a geometria atual; timeout impede prender o lançador.
def query(name):
    return json.loads(subprocess.check_output(['hyprctl', '-j', name], text=True, timeout=2))


# Cálculo separado da consulta para poder testar sem uma sessão gráfica.
def geometry(monitors, cursor, layers):
    def contains(m):
        w, h = m['width'], m['height']
        # Transformações ímpares giram o monitor em 90/270 graus; escala converte
        # pixels físicos em coordenadas lógicas usadas pelo painel.
        if m.get('transform', 0) % 2:
            w, h = h, w
        scale = m.get('scale', 1)
        return m['x'] <= cursor['x'] < m['x'] + w / scale and m['y'] <= cursor['y'] < m['y'] + h / scale
    # Prefere o monitor que contém o cursor. Na ausência dele, usa o focado.
    enabled = [m for m in monitors if not m.get('disabled', False)]
    monitor = next((m for m in enabled if contains(m)),
                   next((m for m in enabled if m.get('focused')), enabled[0]))
    # Parte da reserva superior e confirma a borda real da layer Waybar.
    # Isso evita desenhar o popup sobre a barra.
    top = monitor.get('reserved', [0, 40, 0, 0])[1]
    for level in layers.get(monitor['name'], {}).get('levels', {}).values():
        for layer in level:
            if layer.get('namespace') == 'waybar' and layer['y'] <= monitor['y'] + top:
                top = max(top, layer['y'] + layer['h'] - monitor['y'])
    # x é relativo ao monitor, não ao desktop inteiro; y deixa 8 px de folga.
    return {'monitor': monitor['name'], 'x': round(cursor['x'] - monitor['x']), 'y': round(top + 8)}


if __name__ == '__main__':
    print(json.dumps(geometry(query('monitors'), query('cursorpos'), query('layers'))))
