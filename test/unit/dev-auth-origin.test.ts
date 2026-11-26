import { afterEach, expect, it, vi } from 'vitest'

const original = {
  siteUrl: process.env.NUXT_PUBLIC_SITE_URL,
  proxy: process.env.DEV_PASEO_PROXY,
  nodeEnv: process.env.NODE_ENV
}

afterEach(() => {
  if (original.siteUrl === undefined) delete process.env.NUXT_PUBLIC_SITE_URL
  else process.env.NUXT_PUBLIC_SITE_URL = original.siteUrl
  if (original.proxy === undefined) delete process.env.DEV_PASEO_PROXY
  else process.env.DEV_PASEO_PROXY = original.proxy
  if (original.nodeEnv === undefined) delete process.env.NODE_ENV
  else process.env.NODE_ENV = original.nodeEnv
})

it('uses request origin and trusts only HTTPS Paseo aliases alongside localhost in dev', async () => {
  process.env.NUXT_PUBLIC_SITE_URL = 'http://localhost:3400'
  process.env.DEV_PASEO_PROXY = '1'
  process.env.NODE_ENV = 'development'
  vi.resetModules()
  const config = (await import('../../server/auth.config')).default
  const auth = config({ requestOrigin: 'https://web--example.agents-paseo.internal.rsantamaria.xyz' } as never)
  expect(auth.trustedOrigins).toContain('http://localhost:3400')
  expect(auth.trustedOrigins).toContain('https://*.agents-paseo.internal.rsantamaria.xyz')
  expect(auth.trustedOrigins).not.toContain('http://*.agents-paseo.internal.rsantamaria.xyz')
})

it('keeps production origin restricted even when dev proxy flag is present', async () => {
  process.env.NUXT_PUBLIC_SITE_URL = 'https://clinic.example.test'
  process.env.DEV_PASEO_PROXY = '1'
  process.env.NODE_ENV = 'production'
  vi.resetModules()
  const config = (await import('../../server/auth.config')).default
  expect(config({ requestOrigin: 'https://web--example.agents-paseo.internal.rsantamaria.xyz' } as never).trustedOrigins).toEqual(['https://clinic.example.test'])
})
