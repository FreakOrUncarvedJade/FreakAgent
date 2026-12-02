<script setup>
import { dialogState, settleDialog } from '@/services/dialog'
</script>

<template>
  <teleport to="body">
    <div v-if="dialogState.open" class="dlg-mask" @click.self="settleDialog(false)">
      <div class="dlg-panel" role="dialog" aria-modal="true">
        <div class="dlg-title">{{ dialogState.title }}</div>
        <div class="dlg-message">{{ dialogState.message }}</div>
        <div class="dlg-actions">
          <button class="btn btn-ghost" @click="settleDialog(false)">
            {{ dialogState.cancelText }}
          </button>
          <button
            class="btn"
            :class="dialogState.danger ? 'dlg-danger' : 'btn-primary'"
            @click="settleDialog(true)"
          >
            {{ dialogState.confirmText }}
          </button>
        </div>
      </div>
    </div>
  </teleport>
</template>

<style scoped>
.dlg-mask {
  position: fixed;
  inset: 0;
  background: rgba(15, 23, 42, 0.35);
  display: flex;
  align-items: center;
  justify-content: center;
  z-index: 400;
}
.dlg-panel {
  width: 380px;
  max-width: 90vw;
  background: var(--bg-base);
  border: 1px solid var(--border);
  border-radius: var(--radius);
  box-shadow: var(--shadow-lg);
  padding: 22px 24px;
}
.dlg-title {
  font-size: var(--font-size-base);
  font-weight: 600;
  margin-bottom: 10px;
}
.dlg-message {
  font-size: var(--font-size-sm);
  color: var(--text-secondary);
  line-height: 1.7;
  white-space: pre-line;
  margin-bottom: 20px;
}
.dlg-actions {
  display: flex;
  justify-content: flex-end;
  gap: 10px;
}
.dlg-danger {
  background: var(--danger);
  color: #fff;
}
.dlg-danger:hover {
  background: #c94a42;
}
</style>
