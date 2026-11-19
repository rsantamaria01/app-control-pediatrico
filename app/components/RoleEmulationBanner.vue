<script setup lang="ts">
const emulationFetch = useFetch<{ available: boolean, active: { role: 'ADMIN' | 'DOCTOR' | 'ASSISTANT' | 'PATIENT', name: string | null } | null }>('/api/auth/emulacion', { key: 'role-emulation-state', default: () => ({ available: false, active: null }) })
const { data: state, refresh } = emulationFetch
defineExpose({ refresh })
await emulationFetch
const roles = { ADMIN: 'Administración', DOCTOR: 'Médico', ASSISTANT: 'Asistente', PATIENT: 'Representante' }
const error = ref('')
async function stop() {
  try {
    await $fetch('/api/auth/emulacion', { method: 'DELETE' })
    await refresh()
    await navigateTo('/admin/inicio', { external: true })
  } catch { error.value = 'No se pudo salir de la emulación.' }
}
// The banner is fixed; publish its real height (it wraps on phones) so the shell starts below it.
const banner = ref<HTMLElement>()
let observer: ResizeObserver | undefined
const setOffset = (px: number) => document.documentElement.style.setProperty('--emulation-h', `${px}px`)
onMounted(() => {
  observer = new ResizeObserver(([entry]) => setOffset((entry!.target as HTMLElement).offsetHeight))
  watch(banner, (el, old) => {
    if (old) observer!.unobserve(old)
    if (el) observer!.observe(el)
    else setOffset(0)
  }, { immediate: true })
})
onUnmounted(() => {
  observer?.disconnect()
  setOffset(0)
})
</script>

<template>
  <div
    v-if="state?.active"
    ref="banner"
    role="status"
    class="fixed inset-x-0 top-0 z-[90] flex min-h-12 flex-wrap items-center justify-center gap-x-3 gap-y-1 border-b border-warning bg-warning/15 px-4 py-2 text-sm font-semibold text-highlighted backdrop-blur"
  >
    <span>
      Emulando: {{ roles[state.active.role] }}<template v-if="state.active.name"> · {{ state.active.name }}</template>
    </span>
    <UButton
      color="warning"
      variant="outline"
      size="sm"
      class="min-h-10"
      @click="stop"
    >
      Salir de emulación
    </UButton>
    <span
      v-if="error"
      role="alert"
    >{{ error }}</span>
  </div>
</template>
