#!/bin/bash
set -e

CONFIG_DIR="/home/node/.openclaw"
CREDENTIALS_DIR="$CONFIG_DIR/credentials"
AUTH_FILE="$CONFIG_DIR/agents/main/agent/auth-profiles.json"
LARK_SECRETS_FILE="$CREDENTIALS_DIR/lark.secrets.json"
INIT_FLAG="/home/node/.initialized"

echo "========================================="
echo "OpenClaw Container Starting..."
echo "========================================="

# 检查是否以 root 运行
if [ "$(id -u)" = "0" ]; then
    # 快速检查：只在首次运行时修复权限
    if [ ! -f "$INIT_FLAG" ]; then
        echo "🔧 First run - performing full permission setup..."
        
        # 创建配置目录（如果不存在）
        if [ ! -d "$CONFIG_DIR" ]; then
            echo "   → Creating $CONFIG_DIR"
            mkdir -p "$CONFIG_DIR"
        fi
        
        # 创建 credentials 目录（如果不存在）
        if [ ! -d "$CREDENTIALS_DIR" ]; then
            echo "   → Creating $CREDENTIALS_DIR"
            mkdir -p "$CREDENTIALS_DIR"
        fi
        
        # 修复配置目录权限（目录权限 755）
        echo "   → Setting ownership for $CONFIG_DIR"
        chown -R node:node "$CONFIG_DIR" 2>/dev/null || echo "   ⚠️  chown failed (expected on Windows bind mount)"
        
        echo "   → Setting directory permissions (755) for $CONFIG_DIR"
        find "$CONFIG_DIR" -type d -exec chmod 755 {} \; 2>/dev/null || echo "   ⚠️  chmod for directories failed"
        
        # 修复普通文件权限（644），排除密钥文件
        echo "   → Setting regular file permissions (644)"
        find "$CONFIG_DIR" -type f -not -name "*.secrets.json" -exec chmod 644 {} \; 2>/dev/null || echo "   ⚠️  chmod for regular files failed"
        
        # 特别处理 lark.secrets.json（必须 600）
        if [ -f "$LARK_SECRETS_FILE" ]; then
            echo "   → 🔐 Setting strict permissions (600) for lark.secrets.json"
            chown node:node "$LARK_SECRETS_FILE" 2>/dev/null || true
            chmod 600 "$LARK_SECRETS_FILE" 2>/dev/null || true
            
            # 验证权限
            CURRENT_PERM=$(stat -c "%a" "$LARK_SECRETS_FILE" 2>/dev/null || stat -f "%Lp" "$LARK_SECRETS_FILE" 2>/dev/null)
            if [ "$CURRENT_PERM" = "600" ]; then
                echo "   ✅ lark.secrets.json permission verified (600)"
            else
                echo "   ⚠️  lark.secrets.json permission is $CURRENT_PERM, expected 600"
            fi
        else
            echo "   ℹ️  lark.secrets.json not found, skipping"
        fi
        
        # 处理其他可能的 secrets 文件（保持统一安全策略）
        if [ -d "$CREDENTIALS_DIR" ]; then
            echo "   → 🔐 Setting strict permissions (600) for all *.secrets.json files"
            find "$CREDENTIALS_DIR" -name "*.secrets.json" -exec chmod 600 {} \; 2>/dev/null || true
        fi
        
        # 处理 auth-profiles.json
        if [ -f "$AUTH_FILE" ]; then
            echo "   → Setting permissions for auth-profiles.json"
            chown node:node "$AUTH_FILE" 2>/dev/null || true
            chmod 644 "$AUTH_FILE" 2>/dev/null || true
        fi
        
        # 创建初始化标记文件
        touch "$INIT_FLAG"
        echo "✅ First-time permission setup completed"
    else
        echo "✅ Quick startup - permissions already configured"
        # 只在标记文件存在时跳过权限修复，但仍做必要的目录检查
        if [ ! -d "$CONFIG_DIR" ]; then
            mkdir -p "$CONFIG_DIR"
        fi
        if [ ! -d "$CREDENTIALS_DIR" ]; then
            mkdir -p "$CREDENTIALS_DIR"
        fi
    fi
    
    echo "🔄 Switching to node user..."
    # 使用 "$@" 传递所有参数
    if [ $# -eq 0 ]; then
        # 没有参数，使用默认命令
        exec su node -c "openclaw gateway run"
    else
        # 有参数，执行传入的命令
        exec su node -c "$*"
    fi    
else
    echo "ℹ️  Already running as non-root, skipping permission fix"
    exec openclaw gateway run
fi