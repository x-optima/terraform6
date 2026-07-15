#!/usr/bin/env bash
# =============================================================================
# scripts/destroy.sh — удаление инфраструктуры проекта
# =============================================================================
#
# 1) Удаляет образы из Container Registry (иначе terraform destroy
#    не сможет удалить непустой реестр)
# 2) terraform destroy -auto-approve
# 3) Удаляет локальный ansible inventory
#
# Использование:
#   ./scripts/destroy.sh           # с подтверждением
#   ./scripts/destroy.sh -y        # без вопросов
#   FORCE=1 ./scripts/destroy.sh   # то же, без вопросов
#
# Требования: terraform, yc
# Секреты Lockbox connection-* (Managed MySQL) могут остаться до ~7 дней —
# terraform их не удаляет; на работу проекта это не влияет.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="${SCRIPT_DIR}/.."
TF_DIR="${ROOT_DIR}/terraform"
ANSIBLE_DIR="${ROOT_DIR}/ansible"

FORCE="${FORCE:-0}"
for arg in "$@"; do
  case "${arg}" in
    -y|--yes) FORCE=1 ;;
  esac
done

ensure_terraform() {
  [[ -f "${TF_DIR}/terraform.tfvars" ]] || {
    echo "ERROR: нет ${TF_DIR}/terraform.tfvars"
    exit 1
  }
  [[ -f "${TF_DIR}/backend.tfvars" ]] || {
    echo "ERROR: нет ${TF_DIR}/backend.tfvars"
    exit 1
  }

  echo "Terraform init"
  (cd "${TF_DIR}" && terraform init -backend-config=backend.tfvars -input=false)
}

# Registry должен быть пустым перед destroy
delete_registry_images() {
  local registry_id
  registry_id=$(cd "${TF_DIR}" && terraform output -json container_registry_id 2>/dev/null \
    | python3 -c '
import json, sys
try:
    v = json.load(sys.stdin)
except Exception:
    v = None
print(v if isinstance(v, str) else "")
' || true)

  # ID реестра YC короткий (обычно crp...); иначе в переменной мог оказаться текст warning
  if [[ -z "${registry_id}" || ${#registry_id} -gt 50 ]]; then
    echo "Registry id not in state — skip image delete"
    return 0
  fi

  echo "Deleting images from registry ${registry_id}"

  local image_ids
  image_ids=$(yc container image list --registry-id "${registry_id}" --format json 2>/dev/null \
    | python3 -c '
import json, sys
try:
    data = json.load(sys.stdin) or []
except Exception:
    data = []
for item in data:
    iid = item.get("id")
    if iid:
        print(iid)
' || true)

  if [[ -z "${image_ids}" ]]; then
    echo "No images to delete"
    return 0
  fi

  # shellcheck disable=SC2086
  yc container image delete ${image_ids} || true

  local n=0
  local left=1
  while [[ "${left}" != "0" && "${n}" -lt 30 ]]; do
    n=$((n + 1))
    left=$(yc container image list --registry-id "${registry_id}" --format json 2>/dev/null \
      | python3 -c '
import json, sys
try:
    print(len(json.load(sys.stdin) or []))
except Exception:
    print(0)
' || echo 0)
    if [[ "${left}" == "0" ]]; then
      echo "Registry empty"
      return 0
    fi
    sleep 2
  done

  echo "WARN: registry may still have images; destroy might fail"
}

terraform_destroy() {
  echo "Terraform destroy"
  (cd "${TF_DIR}" && terraform destroy -auto-approve -input=false)
}

cleanup_local() {
  local inv="${ANSIBLE_DIR}/inventory/hosts.yml"
  if [[ -f "${inv}" ]]; then
    echo "Removing ${inv}"
    rm -f "${inv}"
  fi
}

# --- main ---
echo "=== destroy: netology terraform6 ==="

ensure_terraform

echo ""
echo "Current outputs (if any):"
outputs_json=$(cd "${TF_DIR}" && terraform output -json 2>/dev/null || echo "{}")
if [[ "${outputs_json}" == "{}" || -z "${outputs_json}" ]]; then
  echo "(no outputs — state is empty)"
else
  (cd "${TF_DIR}" && terraform output 2>/dev/null) || true
fi
echo ""

if [[ "${FORCE}" != "1" ]]; then
  read -r -p "Delete all project resources in Yandex Cloud? [y/N] " ans
  case "${ans}" in
    y|Y|yes|YES) ;;
    *)
      echo "Aborted."
      exit 0
      ;;
  esac
fi

echo "=== 1/3 Delete Registry images ==="
delete_registry_images

echo "=== 2/3 Terraform destroy ==="
terraform_destroy

echo "=== 3/3 Local cleanup ==="
cleanup_local

echo ""
echo "=== Done ==="
echo "Note: Lockbox secrets named connection-* (MySQL Connection Manager)"
echo "may remain for about 7 days and can be ignored."
