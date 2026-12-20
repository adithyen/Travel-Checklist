import { getAuthenticatedUser } from '@/lib/auth';
import TravelWebApp from '@/components/TravelWebApp';

export const dynamic = 'force-dynamic';

export default async function HomePage() {
  const user = await getAuthenticatedUser();
  return <TravelWebApp initialUser={user} />;
}
