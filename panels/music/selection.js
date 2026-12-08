// Módulo JavaScript compartilhável, sem janela nem acesso ao D-Bus.
// A função recebe snapshots {id, playing} e retorna somente o id escolhido.
// Essa separação permite testar a regra sem tocar na música do usuário.
.pragma library

// Manual > dedicado tocando > navegador tocando > último disponível.
function chooseId(players, currentId, manualId) {
    // Uma escolha manual válida vence qualquer preferência automática.
    if (manualId && players.some(p => p.id === manualId)) return manualId;
    // No automático, consideramos primeiro só os players em reprodução.
    const playing = players.filter(p => p.playing);
    // Navegadores podem espelhar uma sessão de mídia; priorizamos apps dedicados.
    // O filtro usa o identificador D-Bus, não o nome visível traduzido.
    const dedicated = playing.filter(p => !/^org\.mpris\.MediaPlayer2\.(chromium|firefox|org\.webkit)/.test(p.id));
    const preferred = dedicated.length ? dedicated : playing;
    // Entre candidatos equivalentes, preservamos o atual para evitar alternância.
    if (preferred.length) return preferred.some(p => p.id === currentId) ? currentId : preferred[0].id;
    // Ninguém tocando: mantém o último, inclusive ao pausar. Se ele sumiu, usa
    // o primeiro disponível; lista vazia retorna "", que o serviço transforma em null.
    return players.some(p => p.id === currentId) ? currentId : (players[0]?.id || "");
}
