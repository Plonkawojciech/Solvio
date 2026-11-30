import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'

vi.mock('@/lib/crm/connection', () => ({
  getCrmConnection: vi.fn(),
  markSync: vi.fn().mockResolvedValue(undefined),
}))
vi.mock('@/lib/session', () => ({ getSession: vi.fn() }))

import { GET } from '@/app/api/crm/bank/insights/route'
import { getCrmConnection } from '@/lib/crm/connection'
import { getSession } from '@/lib/session'

const fetchMock = vi.fn()
const reply = (status: number, body: unknown) => new Response(JSON.stringify(body), { status })
const get = (query = '') => GET(new Request(`https://solvio.test/api/crm/bank/insights${query}`))
const BODY = { scope: 'FIRMA', days: 30, groups: [{ key: 'entity:e1', items: [], totals: [] }], series: [], ownTransfers: { count: 0, out: {}, in: {} } }

beforeEach(() => {
  fetchMock.mockReset()
  vi.mocked(getCrmConnection).mockResolvedValue({ baseUrl: 'https://crm.test', apiKey: 'crmk_test', autoPush: false, defaultCategory: 'inne' })
  vi.mocked(getSession).mockResolvedValue({ userId: 'u1' } as Awaited<ReturnType<typeof getSession>>)
  vi.stubGlobal('fetch', fetchMock)
  vi.spyOn(console, 'error').mockImplementation(() => {})
})
afterEach(() => vi.unstubAllGlobals())

describe('GET /api/crm/bank/insights', () => {
  it('oddaje wyliczenie CRM-a bez zmian i przekazuje zakres', async () => {
    fetchMock.mockResolvedValue(reply(200, BODY))
    const res = await get('?scope=PRYWATNE&days=14')
    expect(res.status).toBe(200)
    expect(await res.json()).toEqual(BODY)
    expect(Object.fromEntries(new URL(fetchMock.mock.calls[0][0]).searchParams)).toEqual({ scope: 'PRYWATNE', days: '14' })
  })
  it('403 i 404 z CRM-a to „niedostępne”, nie pusta prognoza', async () => {
    for (const status of [403, 404]) {
      fetchMock.mockResolvedValueOnce(reply(status, { error: 'x' }))
      expect((await get()).status).toBe(404)
    }
  })
  it('odpowiedź bez list to awaria, zły parametr to 400, bez sesji 401', async () => {
    fetchMock.mockResolvedValue(reply(200, { ok: true }))
    expect((await get()).status).toBe(502)
    expect((await get('?days=500')).status).toBe(400)
    expect((await get('?scope=ALL')).status).toBe(400)
    vi.mocked(getSession).mockResolvedValue(null as Awaited<ReturnType<typeof getSession>>)
    expect((await get()).status).toBe(401)
  })
})
