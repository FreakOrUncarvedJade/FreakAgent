import { reactive } from 'vue'

// 全局确认框状态：替代浏览器原生 confirm，统一渲染为站内小弹窗。
export const dialogState = reactive({
  open: false,
  title: '请确认',
  message: '',
  confirmText: '确定',
  cancelText: '取消',
  danger: false
})

let resolver = null

export function askConfirm(message, options = {}) {
  dialogState.open = true
  dialogState.message = message
  dialogState.title = options.title || '请确认'
  dialogState.danger = !!options.danger
  dialogState.confirmText = options.confirmText || (options.danger ? '删除' : '确定')
  dialogState.cancelText = options.cancelText || '取消'
  return new Promise((resolve) => {
    resolver = resolve
  })
}

export function settleDialog(ok) {
  dialogState.open = false
  const done = resolver
  resolver = null
  if (done) done(ok)
}
