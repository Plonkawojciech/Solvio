import { z } from 'zod'
import type { CrmConnection } from './connection'
import { call, withConnection, type CrmResult } from './http'

/**
 * Stałe płatności i najbliższe terminy z CRM-a (`GET /api/v1/bank/insights`) —
 * TYLKO odczyt. CRM liczy wszystko (serie, prognozę, sumy na podmiot), apka
 * pokazuje dokładnie to samo co web; tu niczego nie przeliczamy.
 *
 * 403 (prywatne dla cudzego klucza) i 404 (CRM bez tej trasy) wychodzą jako 404
 * „niedostępne", nigdy jako pusta prognoza: pusta lista znaczyłaby „nic do
 * zapłaty", a to nieprawda, gdy po prostu nie mamy danych.
 */

export const insightsQuery = z.object({
  scope: z.enum(['FIRMA', 'PRYWATNE'], 'Zakres: FIRMA albo PRYWATNE').default('FIRMA'),
  days: z
    .string()
    .regex(/^\d{1,2}$/, 'Liczba dni 1-90')
    .transform(Number)
    .refine((n) => n >= 1 && n <= 90, 'Liczba dni 1-90')
    .optional(),
})

type Raw = Record<string, unknown>

export function getBankInsights(userId: string, params: z.infer<typeof insightsQuery>) {
  const work = async (conn: CrmConnection): Promise<CrmResult<Raw>> => {
    const q = new URLSearchParams({ scope: params.scope })
    if (params.days) q.set('days', String(params.days))
    const res = await call<Raw>(conn, `/api/v1/bank/insights?${q}`)
    if (res.status === 403 || res.status === 404) {
      return { ok: false, status: 404, data: null, error: 'Prognoza niedostępna' }
    }
    if (!res.ok) return { ...res, data: null }
    if (!Array.isArray(res.data?.groups) || !Array.isArray(res.data?.series)) {
      return { ok: false, status: 502, data: null, error: 'CRM oddał nieoczekiwaną odpowiedź' }
    }
    return { ok: true, status: 200, data: res.data, error: null }
  }
  return withConnection<Raw>(userId, work, (res) => res.status !== 404)
}
