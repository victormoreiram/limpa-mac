#!/bin/bash

# Garantir que $HOME aponte para o usuário real mesmo se rodado com sudo
USER_HOME=$(eval echo ~${SUDO_USER:-$USER})

echo "=========================================="
echo "🧹 SCRIPT DE LIMPEZA AVANÇADA DO MACOS"
echo "=========================================="
read -p "Tem certeza que deseja iniciar a limpeza? (s/n): " confirmacao

if [[ ! "$confirmacao" =~ ^[Ss]$ ]]; then
    echo "❌ Operação cancelada."
    exit 0
fi

# Solicitar senha de administrador no início e manter ativa
sudo -v
while true; do sudo -n true; sleep 60; kill -0 "$$" || exit; done 2>/dev/null &

# Capturar espaço livre inicial (em KB)
ESPACO_INICIAL=$(df -k / | tail -1 | awk '{print $4}')

# Rastrear apps de nuvem que estavam abertos para reabrir depois
GDRIVE_WAS_RUNNING=false
ONEDRIVE_WAS_RUNNING=false

fechar_app_se_aberto() {
    local app_name="$1"
    if pgrep -x "$app_name" >/dev/null 2>&1; then
        echo "⏸️  Encerrando $app_name para liberar o cache com segurança..."
        osascript -e "tell application \"$app_name\" to quit" >/dev/null 2>&1
        sleep 3
        if pgrep -x "$app_name" >/dev/null 2>&1; then
            pkill -x "$app_name" 2>/dev/null
            sleep 1
        fi
        return 0
    fi
    return 1
}

echo -e "\n--- 0. Preparando Google Drive e OneDrive ---"
if fechar_app_se_aberto "Google Drive"; then
    GDRIVE_WAS_RUNNING=true
fi
if fechar_app_se_aberto "OneDrive"; then
    ONEDRIVE_WAS_RUNNING=true
fi

# Lista de diretórios seguros para esvaziar completamente
PASTAS_PARA_LIMPAR=(
    # Caches e Logs do Usuário e Sistema
    "$USER_HOME/Library/Caches"
    "/Library/Caches"
    "$USER_HOME/Library/Logs"
    "/Library/Updates"
    "$USER_HOME/.Trash"

    # Relatórios de Crash / Diagnóstico
    "$USER_HOME/Library/Application Support/CrashReporter"
    "$USER_HOME/Library/Logs/DiagnosticReports"
    "/Library/Logs/DiagnosticReports"

    # Estados Salvos de Aplicativos
    "$USER_HOME/Library/Saved Application State"

    # Xcode e Desenvolvimento Apple
    "$USER_HOME/Library/Caches/com.apple.dt.Xcode"
    "$USER_HOME/Library/Logs/Xcode"
    "$USER_HOME/Library/Developer/Xcode/DerivedData"
    "$USER_HOME/Library/Developer/Xcode/Index.noindex"
    "$USER_HOME/Library/Developer/Xcode/iOS DeviceSupport"
    "$USER_HOME/Library/Developer/CoreSimulator/Caches"
    "$USER_HOME/Library/Caches/org.carthage.CarthageKit"
    "$USER_HOME/Library/Caches/com.apple.swiftpm"

    # Caches de Apps Pesados (executados apenas se existirem)
    "$USER_HOME/Library/Application Support/Slack/Cache"
    "$USER_HOME/Library/Application Support/Slack/Service Worker/CacheStorage"
    "$USER_HOME/Library/Application Support/discord/Cache"
    "$USER_HOME/Library/Application Support/discord/Code Cache"
    "$USER_HOME/Library/Application Support/Spotify/PersistentCache"
    "$USER_HOME/Library/Application Support/Code/Cache"
    "$USER_HOME/Library/Application Support/Code/CachedData"
    "$USER_HOME/Library/Application Support/Code/User/workspaceStorage"

    # Gerenciadores de Pacotes (Arquivos brutos de cache)
    "$USER_HOME/.npm/_cacache"
    "$USER_HOME/.cache/pip"
    "$USER_HOME/Library/Caches/Homebrew"
    "$USER_HOME/Library/Caches/CocoaPods"
    "$USER_HOME/Library/Caches/Yarn"

    # Google Drive (caches e logs; evita apagar a raiz do DriveFS)
    "$USER_HOME/Library/Caches/com.google.GoogleDrive"
    "$USER_HOME/Library/Application Support/Google/DriveFS/Logs"

    # OneDrive (caches e logs do container/app)
    "$USER_HOME/Library/Containers/com.microsoft.OneDrive-mac/Data/Library/Caches"
    "$USER_HOME/Library/Containers/com.microsoft.OneDrive-mac/Data/Library/Logs"
    "$USER_HOME/Library/Application Support/OneDrive/logs"
    "$USER_HOME/Library/Caches/OneDrive"
)

# Função para limpar o conteúdo de uma pasta (incluindo arquivos ocultos)
limpar_pasta() {
    local pasta="$1"
    if [ -d "$pasta" ]; then
        echo "Limpando: $pasta"
        sudo find "$pasta" -mindepth 1 -maxdepth 1 -exec rm -rf {} + 2>/dev/null
        echo "✅ Conteúdo de $pasta removido."
    else
        echo "⏭️  Ignorando (não encontrado): $pasta"
    fi
}

echo -e "\n--- 1. Limpando Diretórios de Cache e Logs ---"
for pasta in "${PASTAS_PARA_LIMPAR[@]}"; do
    limpar_pasta "$pasta"
done

# Limpeza direcionada de subpastas de cache do DriveFS (sem mexer em metadados críticos)
DRIVEFS_DIR="$USER_HOME/Library/Application Support/Google/DriveFS"
if [ -d "$DRIVEFS_DIR" ]; then
    echo "Limpando caches temporários do DriveFS..."
    find "$DRIVEFS_DIR" -maxdepth 2 -type d \( -iname "*cache*" -o -iname "*temp*" \) -exec rm -rf {} + 2>/dev/null
    echo "✅ Caches temporários do DriveFS limpos."
fi

echo -e "\n--- 2. Limpando /var/log de forma segura ---"
sudo find /var/log -type f \( -name "*.log" -o -name "*.gz" -o -name "*.bz2" -o -name "*.out" -o -name "*.old" \) -delete 2>/dev/null
echo "✅ Logs de sistema (/var/log) limpos."

echo -e "\n--- 3. Limpando arquivos temporários antigos (/tmp) ---"
sudo find /private/var/tmp -mindepth 1 -mtime +3 -delete 2>/dev/null
echo "✅ Arquivos temporários antigos removidos."

echo -e "\n--- 4. Ferramentas de Desenvolvimento e Sistema ---"

# Simulador do Xcode: remove simuladores que não são mais suportados pela versão atual
if command -v xcrun &> /dev/null; then
    echo "Removendo simuladores indisponíveis do Xcode..."
    xcrun simctl delete unavailable 2>/dev/null
    echo "✅ Simuladores obsoletos removidos."
fi

# Homebrew Cleanup
if command -v brew &> /dev/null; then
    echo "Executando limpeza do Homebrew..."
    brew cleanup --prune=all -s 2>/dev/null
    echo "✅ Homebrew limpo."
fi

# Limpar cache de miniaturas do QuickLook (Finder)
echo "Resetando cache do QuickLook..."
qlmanage -r cache &>/dev/null
echo "✅ Cache do QuickLook limpo."

# Limpar cache de DNS
echo "Limpando cache de DNS..."
sudo dscacheutil -flushcache 2>/dev/null
sudo killall -HUP mDNSResponder 2>/dev/null
echo "✅ Cache de DNS renovado."

# Reabrir apps de nuvem se estavam ativos antes da limpeza
echo -e "\n--- 5. Reabrindo serviços de nuvem ---"
if [ "$GDRIVE_WAS_RUNNING" = true ]; then
    open -a "Google Drive" 2>/dev/null
    echo "▶️  Google Drive reaberto."
fi
if [ "$ONEDRIVE_WAS_RUNNING" = true ]; then
    open -a "OneDrive" 2>/dev/null
    echo "▶️  OneDrive reaberto."
fi

# Cálculo do espaço recuperado
ESPACO_FINAL=$(df -k / | tail -1 | awk '{print $4}')
DIFERENCA_KB=$((ESPACO_FINAL - ESPACO_INICIAL))

echo "=========================================="
if [ "$DIFERENCA_KB" -gt 0 ]; then
    DIFERENCA_MB=$((DIFERENCA_KB / 1024))
    echo "🎉 Limpeza concluída! Espaço aproximado liberado: ${DIFERENCA_MB} MB"
else
    echo "🎉 Limpeza concluída! Seu sistema já estava bem enxuto."
fi
echo "=========================================="
