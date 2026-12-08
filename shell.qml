import Quickshell
import "panels/audio"
import "panels/music"

// Ponto de entrada: cada painel possui sua interface e serviço em panels/.
ShellRoot {
    AudioPanel {}
    MusicPanel {}
}
