import { NextResponse } from 'next/server'
import { getBankInsights, insightsQuery } from '@/lib/crm/insights'
import { fromCrm, readQuery, requireUser } from '@/lib/crm/route-helpers'

export const dynamic = 'force-dynamic'

/** Stałe płatności i najbliższe terminy (firma albo prywatne). Tylko odczyt —
 *  potwierdzanie serii i zapłat zostaje na webie. */
export async function GET(req: Request) {
  const user = await requireUser()
  if (user instanceof NextResponse) return user
  const query = readQuery(req, insightsQuery)
  if (query instanceof NextResponse) return query
  return fromCrm(await getBankInsights(user, query), 'CRM niedostępny')
}
