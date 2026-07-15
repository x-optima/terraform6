#!/usr/bin/env bash
# =============================================================================
# scripts/setup-iam.sh — однократная настройка IAM для Terraform SA
# =============================================================================
#
# НЕ является частью deploy.sh. Запускать ДО первого terraform apply,
# если apply завершается с PermissionDenied.
#
# Запускать от пользователя YC с правами admin на каталог (не от SA).
#
# Использование:
#   ./scripts/setup-iam.sh <folder_id> <terraform_sa_id>

set -euo pipefail

if [[ $# -lt 2 ]]; then
  echo "Usage: $0 <folder_id> <terraform_service_account_id>"
  echo "Example: $0 b1gxxxxxxxxxxxxxxxx ajexxxxxxxxxxxxxxxx"
  exit 1
fi

FOLDER_ID="$1"
TF_SA_ID="$2"

# Роли, необходимые Terraform SA для создания всех ресурсов проекта
for ROLE in editor iam.serviceAccounts.admin lockbox.admin container-registry.admin; do
  echo "Grant ${ROLE} -> serviceAccount:${TF_SA_ID}"
  yc resource-manager folder add-access-binding "$FOLDER_ID" \
    --role "$ROLE" --subject "serviceAccount:${TF_SA_ID}"
done

echo "Done. Run: cd terraform && terraform apply"
