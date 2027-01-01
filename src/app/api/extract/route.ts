import type { NextRequest } from 'next/server';
import { POST as dispatch } from '../[...path]/route';

export const runtime = 'nodejs';

export function POST(request: NextRequest) {
  return dispatch(request, { params: Promise.resolve({ path: ['extract'] }) });
}
