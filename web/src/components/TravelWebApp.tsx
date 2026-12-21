'use client';

import React, { useCallback, useEffect, useMemo, useState } from 'react';
import {
  AlertTriangle,
  Backpack,
  Check,
  CheckCircle2,
  ClipboardCheck,
  Download,
  Home,
  KeyRound,
  Lock,
  LogOut,
  Moon,
  PackageCheck,
  Plus,
  RefreshCw,
  ShieldCheck,
  ShoppingBag,
  ShoppingCart,
  Sun,
  Trash2,
  Undo2,
  Wallet,
} from 'lucide-react';
import { ACQUISITION_SOURCES, BUILT_IN_TEMPLATES, DEFAULT_CATEGORIES, TRIP_TYPES, UNITS } from '@/lib/constants';
import {
  createKeyVerifier,
  decryptString,
  deriveMasterKey,
  encryptString,
  generateSaltBase64,
  verifyKeyAgainstVerifier,
} from '@/lib/e2ee';
import { computeInventory, formatQty, type InventoryQuantitiesInput } from '@/lib/inventory';

interface AuthUser {
  userId: string;
  email: string;
  name: string;
}

interface JourneyRow {
  id: string;
  name: string;
  tripType: string;
  customTripType?: string | null;
  status: string;
  startAt: string;
  expectedReturnAt?: string | null;
  currency: string;
  budgetAmount?: number | null;
  expenseTrackingEnabled: boolean;
  notes?: string | null;
  createdAt?: string;
  updatedAt?: string;
}

interface JourneyItemRow extends InventoryQuantitiesInput {
  id: string;
  journeyId: string;
  name: string;
  categoryId?: string | null;
  unit: string;
  itemType: string;
  priority: string;
  ownerType: string;
  ownerName?: string | null;
  isLastMinute: boolean;
  purchasePrice?: number | null;
  currency?: string | null;
  merchant?: string | null;
  notes?: string | null;
  createdAt?: string;
  updatedAt?: string;
}

interface BagRow {
  id: string;
  journeyId: string;
  name: string;
  bagType: string;
  emptyWeightGrams?: number | null;
  maxWeightGrams?: number | null;
  isCabin: boolean;
  status: string;
  qrToken: string;
}

interface CheckpointRow {
  id: string;
  journeyId: string;
  name: string;
  location?: string | null;
  completedAt?: string | null;
  totalExpectedItemsSnapshot?: number | null;
  verifiedItemsSnapshot?: number | null;
  missingItemsSnapshot?: number | null;
  selectiveBagIds?: string[];
  selectiveItemIds?: string[];
}

interface VerificationRow {
  id: string;
  checkpointId: string;
  journeyItemId: string;
  itemNameSnapshot: string;
  expectedQtySnapshot: number;
  status: string;
}

interface ShoppingRow {
  id: string;
  journeyId: string;
  name: string;
  quantity: number;
  unit: string;
  estimatedPrice?: number | null;
  isPurchased: boolean;
  movedToPacking: boolean;
  linkedJourneyItemId?: string | null;
}

interface TaskRow {
  id: string;
  journeyId: string;
  title: string;
  phase: string;
  isCompleted: boolean;
}

interface ExpenseRow {
  id: string;
  journeyId: string;
  title: string;
  category: string;
  phase: string;
  amount: number;
  currency: string;
  spentAt: string;
}

interface EventRow {
  id: string;
  journeyId: string;
  journeyItemId: string;
  eventType: string;
  quantityDelta: number;
  note?: string | null;
  actorName?: string | null;
  isReversed: boolean;
  occurredAt: string;
}

interface CompartmentRow {
  id: string;
  bagId: string;
  name: string;
}

interface AllocationRow {
  id: string;
  journeyItemId: string;
  bagId: string;
  compartmentId?: string | null;
  quantity: number;
}

interface EncryptedVaultSnapshot {
  app: 'TravelChecklist';
  schemaVersion: number;
  exportedAt: string;
  journeys: JourneyRow[];
  bags: BagRow[];
  compartments?: CompartmentRow[];
  journeyItems: JourneyItemRow[];
  itemAllocations: AllocationRow[];
  checkpoints: CheckpointRow[];
  checkpointVerifications: VerificationRow[];
  shoppingItems: ShoppingRow[];
  journeyTasks: TaskRow[];
  expenses: ExpenseRow[];
  inventoryEvents: EventRow[];
  [key: string]: unknown;
}

function emptySnapshot(): EncryptedVaultSnapshot {
  return {
    app: 'TravelChecklist',
    schemaVersion: 1,
    exportedAt: new Date().toISOString(),
    journeys: [],
    bags: [],
    compartments: [],
    journeyItems: [],
    itemAllocations: [],
    checkpoints: [],
    checkpointVerifications: [],
    shoppingItems: [],
    journeyTasks: [],
    expenses: [],
    inventoryEvents: [],
  };
}

export default function TravelWebApp({ initialUser }: { initialUser: AuthUser | null }) {
  const [user, setUser] = useState<AuthUser | null>(initialUser);
  const [dark, setDark] = useState(true);
  const [vaultKey, setVaultKey] = useState<CryptoKey | null>(null);
  const [vaultSalt, setVaultSalt] = useState<string | null>(null);
  const [vaultVerifier, setVaultVerifier] = useState<string | null>(null);
  const [vaultVersion, setVaultVersion] = useState<number | null>(null);
  const [snapshot, setSnapshot] = useState<EncryptedVaultSnapshot>(emptySnapshot());
  const [passphraseInput, setPassphraseInput] = useState('');
  const [passphraseError, setPassphraseError] = useState<string | null>(null);
  const [syncingVault, setSyncingVault] = useState(false);

  const [selectedJourneyId, setSelectedJourneyId] = useState<string | null>(null);
  const [statusFilter, setStatusFilter] = useState<'all' | 'upcoming' | 'ongoing' | 'previous'>('all');
  const [coreTab, setCoreTab] = useState<'packing' | 'acquired' | 'return'>('packing');
  const [sidePanel, setSidePanel] = useState<'none' | 'bags' | 'checkpoints' | 'shopping' | 'tasks' | 'expenses' | 'privacy'>('none');
  const [search, setSearch] = useState('');
  const [hideDone, setHideDone] = useState(false);
  const [quickAddName, setQuickAddName] = useState('');
  const [toast, setToast] = useState<string | null>(null);

  // Modals
  const [showNewTrip, setShowNewTrip] = useState(false);
  const [editingJourney, setEditingJourney] = useState<JourneyRow | null>(null);
  const [showAddItemModal, setShowAddItemModal] = useState(false);
  const [showAcquireModal, setShowAcquireModal] = useState(false);
  const [showBulkModal, setShowBulkModal] = useState(false);
  const [activeItemModal, setActiveItemModal] = useState<JourneyItemRow | null>(null);

  // Email auth form state
  const [authMode, setAuthMode] = useState<'login' | 'register'>('login');
  const [email, setEmail] = useState('');
  const [password, setPassword] = useState('');
  const [fullName, setFullName] = useState('');
  const [authError, setAuthError] = useState<string | null>(null);

  useEffect(() => {
    document.documentElement.classList.toggle('dark', dark);
  }, [dark]);

  const showToast = useCallback((msg: string) => {
    setToast(msg);
    setTimeout(() => setToast((curr) => (curr === msg ? null : curr)), 3500);
  }, []);

  const fetchVaultMeta = useCallback(async () => {
    if (!user) return;
    const res = await fetch('/api/vault');
    if (res.ok) {
      const data = await res.json();
      setVaultSalt(data.e2eeSalt ?? generateSaltBase64());
      setVaultVerifier(data.e2eeVerifier ?? null);
      setVaultVersion(data.vault?.version ?? null);
      return data as {
        e2eeSalt: string;
        e2eeVerifier: string | null;
        vault: { iv: string; ciphertext: string; version: number } | null;
      };
    }
    return null;
  }, [user]);

  useEffect(() => {
    if (user) {
      fetchVaultMeta();
    }
  }, [user, fetchVaultMeta]);

  async function unlockVault(e?: React.FormEvent) {
    if (e) e.preventDefault();
    setPassphraseError(null);
    if (passphraseInput.trim().length < 6) {
      setPassphraseError('Passphrase must be at least 6 characters.');
      return;
    }

    setSyncingVault(true);
    try {
      const meta = await fetchVaultMeta();
      const salt = meta?.e2eeSalt ?? vaultSalt ?? generateSaltBase64();
      const key = await deriveMasterKey(passphraseInput, salt);

      if (meta?.e2eeVerifier) {
        const ok = await verifyKeyAgainstVerifier(key, meta.e2eeVerifier);
        if (!ok) {
          setPassphraseError('Incorrect encryption passphrase. Unable to decrypt vault.');
          return;
        }
      }

      let loaded = emptySnapshot();
      if (meta?.vault) {
        const plain = await decryptString(meta.vault.iv, meta.vault.ciphertext, key);
        loaded = { ...emptySnapshot(), ...JSON.parse(plain) };
      }

      setVaultSalt(salt);
      setVaultKey(key);
      setSnapshot(loaded);
      if (loaded.journeys.length > 0 && !selectedJourneyId) {
        setSelectedJourneyId(loaded.journeys[0].id);
      }

      // Initialize verifier if first time
      if (!meta?.e2eeVerifier) {
        const newVerifier = await createKeyVerifier(key);
        const enc = await encryptString(JSON.stringify(loaded), key);
        const putRes = await fetch('/api/vault', {
          method: 'PUT',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            iv: enc.iv,
            ciphertext: enc.ciphertext,
            e2eeSalt: salt,
            e2eeVerifier: newVerifier,
          }),
        });
        if (putRes.ok) {
          const putData = await putRes.json();
          setVaultVerifier(newVerifier);
          setVaultVersion(putData.version);
        }
      }
      showToast('Zero-Knowledge Vault unlocked');
    } catch (err) {
      setPassphraseError(err instanceof Error ? err.message : 'Failed to unlock vault');
    } finally {
      setSyncingVault(false);
    }
  }

  const persistEncryptedSnapshot = useCallback(
    async (next: EncryptedVaultSnapshot) => {
      const updated = { ...next, exportedAt: new Date().toISOString() };
      setSnapshot(updated);
      if (!vaultKey || !vaultSalt) return;
      setSyncingVault(true);
      try {
        const enc = await encryptString(JSON.stringify(updated), vaultKey);
        const res = await fetch('/api/vault', {
          method: 'PUT',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            iv: enc.iv,
            ciphertext: enc.ciphertext,
            e2eeSalt: vaultSalt,
            expectedVersion: vaultVersion ?? undefined,
          }),
        });
        if (res.ok) {
          const d = await res.json();
          setVaultVersion(d.version);
        } else if (res.status === 409) {
          showToast('Newer vault version on server — tap Refresh to sync');
        }
      } finally {
        setSyncingVault(false);
      }
    },
    [vaultKey, vaultSalt, vaultVersion, showToast],
  );

  async function handleEmailAuth(e: React.FormEvent) {
    e.preventDefault();
    setAuthError(null);
    const endpoint = authMode === 'login' ? '/api/auth/login' : '/api/auth/register';
    const res = await fetch(endpoint, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, name: fullName }),
    });
    const data = await res.json();
    if (!res.ok) {
      setAuthError(data.error ?? 'Authentication failed');
      return;
    }
    setUser({ userId: data.user.id, email: data.user.email, name: data.user.name });
  }

  async function handleLogout() {
    await fetch('/api/auth/me', { method: 'DELETE' });
    setUser(null);
    setVaultKey(null);
    setSnapshot(emptySnapshot());
    setSelectedJourneyId(null);
    setPassphraseInput('');
  }

  const selectedJourney = useMemo(
    () => snapshot.journeys.find((j) => j.id === selectedJourneyId) ?? null,
    [snapshot.journeys, selectedJourneyId],
  );

  const journeyItems = useMemo(
    () => snapshot.journeyItems.filter((i) => i.journeyId === selectedJourneyId),
    [snapshot.journeyItems, selectedJourneyId],
  );

  const journeyBags = useMemo(
    () => snapshot.bags.filter((b) => b.journeyId === selectedJourneyId),
    [snapshot.bags, selectedJourneyId],
  );

  const journeyCheckpoints = useMemo(
    () => snapshot.checkpoints.filter((c) => c.journeyId === selectedJourneyId),
    [snapshot.checkpoints, selectedJourneyId],
  );

  const journeyShopping = useMemo(
    () => snapshot.shoppingItems.filter((s) => s.journeyId === selectedJourneyId),
    [snapshot.shoppingItems, selectedJourneyId],
  );

  const journeyTasks = useMemo(
    () => snapshot.journeyTasks.filter((t) => t.journeyId === selectedJourneyId),
    [snapshot.journeyTasks, selectedJourneyId],
  );

  const journeyExpenses = useMemo(
    () => snapshot.expenses.filter((e) => e.journeyId === selectedJourneyId),
    [snapshot.expenses, selectedJourneyId],
  );

  const journeyEvents = useMemo(
    () => snapshot.inventoryEvents.filter((e) => e.journeyId === selectedJourneyId),
    [snapshot.inventoryEvents, selectedJourneyId],
  );

  const itemMetrics = useMemo(() => {
    const home = journeyItems.filter((i) => i.source === 'home');
    const packedOut = home.filter((i) => computeInventory(i).isOutboundFullyPacked).length;
    const acq = journeyItems.filter((i) => i.acquiredQty > 0 || i.source !== 'home');
    const ret = journeyItems.filter((i) => computeInventory(i).returnChecklistQty > 1e-6);
    const verifiedHome = ret.filter((i) => computeInventory(i).isVerifiedHomeComplete).length;
    const lost = journeyItems.filter((i) => i.lostQty > 1e-6);
    const lent = journeyItems.filter((i) => i.lentQty > 1e-6);
    const depleted = journeyItems.filter((i) => computeInventory(i).isFullyDepletedInactive);
    return { home, packedOut, acq, ret, verifiedHome, lost, lent, depleted };
  }, [journeyItems]);

  async function mutateItem(itemId: string, action: string, extra: Record<string, unknown> = {}) {
    if (!selectedJourney) return;
    const item = snapshot.journeyItems.find((i) => i.id === itemId);
    if (!item) return;

    const d = computeInventory(item);
    let updatedItem = { ...item };
    let delta = Number(extra.delta ?? 0);
    let eventType = action;

    if (action === 'toggle_outbound') {
      const target = d.isOutboundFullyPacked ? 0 : item.plannedQty;
      delta = target - item.packedOutboundQty;
      updatedItem.packedOutboundQty = target;
      eventType = delta >= 0 ? 'packed_outbound' : 'unpacked_outbound';
    } else if (action === 'set_outbound_qty') {
      const target = Math.max(0, Math.min(Number(extra.qty ?? 0), item.plannedQty));
      delta = target - item.packedOutboundQty;
      updatedItem.packedOutboundQty = target;
      eventType = delta >= 0 ? 'packed_outbound' : 'unpacked_outbound';
    } else if (action === 'toggle_return_packed') {
      const target = d.isReturnFullyPacked ? 0 : d.returnChecklistQty;
      delta = target - item.packedReturnQty;
      updatedItem.packedReturnQty = target;
      eventType = 'packed_return';
    } else if (action === 'toggle_verified_home') {
      const target = d.isVerifiedHomeComplete ? 0 : d.returnChecklistQty;
      delta = target - item.verifiedHomeQty;
      updatedItem.verifiedHomeQty = target;
      eventType = 'verified_home';
    } else if (action === 'acquire_more') {
      if (delta <= 0) return;
      updatedItem.acquiredQty += delta;
      eventType = 'acquired';
    } else if (action === 'consumed') {
      if (delta > d.inHandQty + 1e-6) return showToast('Cannot consume more than available');
      updatedItem.consumedQty += delta;
    } else if (action === 'discarded') {
      if (delta > d.inHandQty + 1e-6) return showToast('Cannot discard more than available');
      updatedItem.discardedQty += delta;
    } else if (action === 'gifted') {
      if (delta > d.inHandQty + 1e-6) return showToast('Cannot gift more than available');
      updatedItem.giftedQty += delta;
    } else if (action === 'left_behind') {
      if (delta > d.inHandQty + 1e-6) return showToast('Exceeds available quantity');
      updatedItem.leftBehindQty += delta;
    } else if (action === 'returned_to_owner') {
      if (delta > d.inHandQty + 1e-6) return showToast('Exceeds available quantity');
      updatedItem.returnedToOwnerQty += delta;
    } else if (action === 'lost') {
      if (delta > d.inHandQty + 1e-6) return showToast('Exceeds available quantity');
      updatedItem.lostQty += delta;
    } else if (action === 'recovered') {
      updatedItem.lostQty = Math.max(0, updatedItem.lostQty - delta);
    } else if (action === 'lent') {
      if (delta > d.inHandQty + 1e-6) return showToast('Exceeds available quantity');
      updatedItem.lentQty += delta;
    } else if (action === 'recovered_from_borrower') {
      updatedItem.lentQty = Math.max(0, updatedItem.lentQty - delta);
    } else if (action === 'undo_event') {
      const ev = snapshot.inventoryEvents.find((e) => e.id === extra.eventId);
      if (!ev || ev.isReversed) return;
      const ed = ev.quantityDelta;
      if (ev.eventType === 'consumed') updatedItem.consumedQty = Math.max(0, updatedItem.consumedQty - ed);
      if (ev.eventType === 'discarded') updatedItem.discardedQty = Math.max(0, updatedItem.discardedQty - ed);
      if (ev.eventType === 'gifted') updatedItem.giftedQty = Math.max(0, updatedItem.giftedQty - ed);
      if (ev.eventType === 'lost') updatedItem.lostQty = Math.max(0, updatedItem.lostQty - ed);
      if (ev.eventType === 'recovered') updatedItem.lostQty += ed;
      if (ev.eventType === 'lent') updatedItem.lentQty = Math.max(0, updatedItem.lentQty - ed);
      eventType = 'undo';
      delta = -ed;
    }

    const nextD = computeInventory(updatedItem);
    updatedItem.packedReturnQty = Math.min(updatedItem.packedReturnQty, nextD.returnChecklistQty);
    updatedItem.verifiedHomeQty = Math.min(updatedItem.verifiedHomeQty, nextD.returnChecklistQty);
    updatedItem.updatedAt = new Date().toISOString();

    const newEv: EventRow = {
      id: crypto.randomUUID(),
      journeyId: selectedJourney.id,
      journeyItemId: item.id,
      eventType,
      quantityDelta: delta,
      note: `${eventType.replaceAll('_', ' ')} (${delta})`,
      actorName: user?.name ?? 'Me',
      isReversed: false,
      occurredAt: new Date().toISOString(),
    };

    const nextEvents =
      action === 'undo_event'
        ? snapshot.inventoryEvents.map((e) => (e.id === extra.eventId ? { ...e, isReversed: true } : e))
        : snapshot.inventoryEvents;

    await persistEncryptedSnapshot({
      ...snapshot,
      journeyItems: snapshot.journeyItems.map((i) => (i.id === itemId ? updatedItem : i)),
      inventoryEvents: [newEv, ...nextEvents],
    });
    if (activeItemModal?.id === itemId) setActiveItemModal(updatedItem);
  }

  async function handleQuickAdd(e: React.FormEvent) {
    e.preventDefault();
    if (!selectedJourney || !quickAddName.trim()) return;
    const now = new Date().toISOString();
    const newItem: JourneyItemRow = {
      id: crypto.randomUUID(),
      journeyId: selectedJourney.id,
      name: quickAddName.trim(),
      categoryId: 'cat_misc',
      unit: 'pieces',
      itemType: 'reusable',
      priority: 'normal',
      source: 'home',
      returnRequirement: 'must_return',
      ownerType: 'self',
      isLastMinute: false,
      plannedQty: 1,
      packedOutboundQty: 0,
      acquiredQty: 0,
      consumedQty: 0,
      discardedQty: 0,
      giftedQty: 0,
      leftBehindQty: 0,
      returnedToOwnerQty: 0,
      lostQty: 0,
      damagedQty: 0,
      lentQty: 0,
      packedReturnQty: 0,
      verifiedHomeQty: 0,
      createdAt: now,
      updatedAt: now,
    };
    setQuickAddName('');
    await persistEncryptedSnapshot({
      ...snapshot,
      journeyItems: [...snapshot.journeyItems, newItem],
    });
  }

  async function applyTemplate(tplId: string) {
    if (!selectedJourney) return;
    const tpl = BUILT_IN_TEMPLATES.find((t) => t.id === tplId);
    if (!tpl) return;
    const now = new Date().toISOString();
    const added: JourneyItemRow[] = tpl.items.map((ti) => ({
      id: crypto.randomUUID(),
      journeyId: selectedJourney.id,
      name: ti.name,
      categoryId: ti.categoryId,
      unit: ti.unit,
      itemType: 'reusable',
      priority: ti.priority,
      source: 'home',
      returnRequirement: 'must_return',
      ownerType: 'self',
      isLastMinute: ti.isLastMinute,
      plannedQty: ti.quantity,
      packedOutboundQty: 0,
      acquiredQty: 0,
      consumedQty: 0,
      discardedQty: 0,
      giftedQty: 0,
      leftBehindQty: 0,
      returnedToOwnerQty: 0,
      lostQty: 0,
      damagedQty: 0,
      lentQty: 0,
      packedReturnQty: 0,
      verifiedHomeQty: 0,
      createdAt: now,
      updatedAt: now,
    }));
    await persistEncryptedSnapshot({
      ...snapshot,
      journeyItems: [...snapshot.journeyItems, ...added],
    });
    showToast(`Applied "${tpl.name}" template`);
  }

  function exportCsv() {
    if (!selectedJourney) return;
    const headers = ['Name', 'Source', 'Unit', 'Planned', 'PackedOut', 'Acquired', 'Consumed', 'Discarded', 'Lost', 'Active', 'ReturnPacked', 'VerifiedHome', 'Status'];
    const lines = [headers.join(',')];
    for (const item of journeyItems) {
      const d = computeInventory(item);
      lines.push([
        `"${item.name.replaceAll('"', '""')}"`,
        item.source,
        item.unit,
        item.plannedQty,
        item.packedOutboundQty,
        item.acquiredQty,
        item.consumedQty,
        item.discardedQty,
        item.lostQty,
        d.availableActiveQty,
        item.packedReturnQty,
        item.verifiedHomeQty,
        `"${d.lifecycleLabel}"`,
      ].join(','));
    }
    const blob = new Blob([lines.join('\n')], { type: 'text/csv;charset=utf-8;' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = `${selectedJourney.name.replaceAll(' ', '_')}_repack.csv`;
    a.click();
    URL.revokeObjectURL(url);
  }

  const filteredJourneys = useMemo(() => {
    return snapshot.journeys.filter((j) => {
      if (statusFilter === 'upcoming') return j.status === 'planning' || j.status === 'upcoming';
      if (statusFilter === 'ongoing') return j.status === 'ongoing';
      if (statusFilter === 'previous') return ['completed', 'cancelled', 'archived'].includes(j.status);
      return true;
    });
  }, [snapshot.journeys, statusFilter]);

  // --------------------------------------------------------------------------
  // 1. SIGN-IN SCREEN (Google OAuth + Zero-Knowledge Privacy Details)
  // --------------------------------------------------------------------------
  if (!user) {
    return (
      <div className="min-h-screen flex items-center justify-center p-4 bg-[var(--bg-canvas)]">
        <div className="w-full max-w-lg rounded-2xl border border-[var(--border-subtle)] bg-[var(--bg-surface)] p-7 shadow-xl space-y-5">
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-3">
              <img src="/repack-logo.png" alt="Repack logo" className="h-14 w-14 object-contain" />
              <div>
                <h1 className="text-xl font-bold tracking-tight">Repack</h1>
                <p className="text-xs text-[var(--text-muted)]">v1.0.5 · Zero-Knowledge Travel Checklists</p>
              </div>
            </div>
            <button
              onClick={() => setDark(!dark)}
              className="p-2 rounded-lg border border-[var(--border-subtle)] text-[var(--text-muted)] hover:text-[var(--text-primary)]"
              aria-label="Toggle theme"
            >
              {dark ? <Sun className="h-4 w-4" /> : <Moon className="h-4 w-4" />}
            </button>
          </div>

          {/* Privacy & End-to-End Encryption Guarantees */}
          <div className="rounded-xl border border-emerald-500/30 bg-emerald-500/10 p-4 space-y-2">
            <div className="flex items-center gap-2 text-emerald-400 font-bold text-xs">
              <ShieldCheck className="h-4 w-4" />
              Zero-Knowledge End-to-End Encryption (Server-Operator Unreadable)
            </div>
            <ul className="text-xs text-[var(--text-muted)] space-y-1.5 list-disc pl-4">
              <li>
                <strong className="text-[var(--text-primary)]">Client-side AES-256-GCM + PBKDF2-SHA256:</strong> Your trips, items, purchases, receipts, and notes are encrypted on your phone or browser before upload.
              </li>
              <li>
                <strong className="text-[var(--text-primary)]">Unreadable to server operators:</strong> Neon PostgreSQL stores only opaque ciphertext blobs—neither the server operator nor other users can read your stored data.
              </li>
              <li>
                <strong className="text-[var(--text-primary)]">Google Sign-In scope:</strong> Uses only <code className="text-sky-400">openid email profile</code> for authentication. Google never receives your encryption key or packing lists.
              </li>
            </ul>
          </div>

          {/* Google Sign-In Primary Option */}
          <a
            href="/api/auth/google?platform=web"
            className="w-full flex items-center justify-center gap-3 rounded-xl bg-white text-slate-900 hover:bg-slate-100 font-semibold py-2.5 px-4 text-sm transition border border-slate-300 shadow-sm"
          >
            <svg className="h-4 w-4" viewBox="0 0 24 24">
              <path fill="#4285F4" d="M23.745 12.27c0-.7-.06-1.4-.19-2.07H12v4.51h6.6c-.29 1.52-1.14 2.82-2.4 3.68v3.05h3.88c2.27-2.09 3.665-5.17 3.665-9.17Z" />
              <path fill="#34A853" d="M12 24c3.24 0 5.95-1.08 7.93-2.91l-3.88-3.05c-1.08.72-2.45 1.16-4.05 1.16-3.12 0-5.77-2.11-6.72-4.96H1.29v3.14C3.26 21.3 7.31 24 12 24Z" />
              <path fill="#FBBC05" d="M5.28 14.24c-.24-.72-.38-1.49-.38-2.24s.14-1.52.38-2.24V6.62H1.29C.47 8.24 0 10.06 0 12s.47 3.76 1.29 5.38l3.99-3.14Z" />
              <path fill="#EA4335" d="M12 4.75c1.77 0 3.35.61 4.6 1.8l3.42-3.42C17.95 1.19 15.24 0 12 0 7.31 0 3.26 2.7 1.29 6.62l3.99 3.14c.95-2.85 3.6-4.96 6.72-4.96Z" />
            </svg>
            Continue with Google
          </a>

          <div className="relative flex items-center py-1">
            <div className="flex-grow border-t border-[var(--border-subtle)]" />
            <span className="mx-3 text-[11px] uppercase text-[var(--text-muted)]">or use email</span>
            <div className="flex-grow border-t border-[var(--border-subtle)]" />
          </div>

          <form onSubmit={handleEmailAuth} className="space-y-3">
            {authMode === 'register' && (
              <input
                type="text"
                placeholder="Your name"
                value={fullName}
                onChange={(e) => setFullName(e.target.value)}
                className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3.5 py-2.5 text-sm outline-none focus:border-sky-500"
              />
            )}
            <input
              type="email"
              required
              placeholder="Email address"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3.5 py-2.5 text-sm outline-none focus:border-sky-500"
            />
            <input
              type="password"
              required
              minLength={6}
              placeholder="Account password (min 6 chars)"
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3.5 py-2.5 text-sm outline-none focus:border-sky-500"
            />
            {authError && <p className="text-xs text-red-400 font-medium">{authError}</p>}
            <button
              type="submit"
              className="w-full rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 font-semibold py-2.5 text-sm transition cursor-pointer"
            >
              {authMode === 'login' ? 'Sign In with Email' : 'Create Repack Account'}
            </button>
          </form>

          <button
            onClick={() => {
              setAuthMode(authMode === 'login' ? 'register' : 'login');
              setAuthError(null);
            }}
            className="w-full text-center text-xs text-sky-400 hover:underline cursor-pointer"
          >
            {authMode === 'login' ? 'Need an account? Register with email' : 'Already have an account? Sign in'}
          </button>
        </div>
      </div>
    );
  }

  // --------------------------------------------------------------------------
  // 2. E2EE PASSPHRASE UNLOCK SCREEN (Shown right after Sign-In!)
  // --------------------------------------------------------------------------
  if (!vaultKey) {
    return (
      <div className="min-h-screen flex items-center justify-center p-4 bg-[var(--bg-canvas)]">
        <div className="w-full max-w-md rounded-2xl border border-[var(--border-subtle)] bg-[var(--bg-surface)] p-7 shadow-xl space-y-5">
          <div className="flex items-center justify-between">
            <div className="flex items-center gap-3">
              <img src="/repack-logo.png" alt="Repack logo" className="h-12 w-12 object-contain" />
              <div>
                <h1 className="text-lg font-bold">Unlock E2EE Vault</h1>
                <p className="text-xs text-[var(--text-muted)]">Signed in as {user.email}</p>
              </div>
            </div>
            <button onClick={handleLogout} className="text-xs text-[var(--text-muted)] hover:underline">
              Sign Out
            </button>
          </div>

          <div className="rounded-xl border border-emerald-500/30 bg-emerald-500/10 p-3.5 space-y-1.5 text-xs text-[var(--text-muted)]">
            <div className="flex items-center gap-1.5 text-emerald-400 font-bold">
              <Lock className="h-3.5 w-3.5" /> Zero-Knowledge Privacy Active
            </div>
            <p>
              Your passphrase derives your <strong>AES-256-GCM</strong> key locally in your browser using <strong>PBKDF2-SHA256 (100,000 rounds)</strong>.
              It is never sent to Repack servers—so the server operator cannot decrypt or inspect your trips.
            </p>
            <p className="text-amber-300">
              Use the same passphrase on your Android phone and Web browser to decrypt your synced vault.
            </p>
          </div>

          <form onSubmit={unlockVault} className="space-y-3">
            <input
              type="password"
              required
              minLength={6}
              autoFocus
              value={passphraseInput}
              onChange={(e) => setPassphraseInput(e.target.value)}
              placeholder={vaultVerifier ? 'Enter your encryption passphrase' : 'Create a personal encryption passphrase (min 6 chars)'}
              className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3.5 py-2.5 text-sm outline-none focus:border-sky-500"
            />
            {passphraseError && <p className="text-xs text-red-400 font-medium">{passphraseError}</p>}
            <button
              type="submit"
              disabled={syncingVault}
              className="w-full inline-flex items-center justify-center gap-2 rounded-xl bg-emerald-500 hover:bg-emerald-400 text-slate-950 font-semibold py-2.5 text-sm transition cursor-pointer"
            >
              <KeyRound className="h-4 w-4" />
              {syncingVault ? 'Deriving Key & Decrypting...' : (vaultVerifier ? 'Decrypt & Open Vault' : 'Set Passphrase & Initialize Vault')}
            </button>
          </form>
        </div>
      </div>
    );
  }

  // --------------------------------------------------------------------------
  // 3. AUTHENTICATED & DECRYPTED REPACK WORKSPACE
  // --------------------------------------------------------------------------
  return (
    <div className="min-h-screen flex flex-col bg-[var(--bg-canvas)] text-[var(--text-primary)]">
      <header className="sticky top-0 z-20 border-b border-[var(--border-subtle)] bg-[var(--bg-surface)]/95 backdrop-blur px-4 lg:px-6 h-14 flex items-center justify-between gap-3">
        <div className="flex items-center gap-3">
          <img src="/repack-logo.png" alt="Repack logo" className="h-10 w-10 object-contain" />
          <span className="font-bold tracking-tight">Repack</span>
          <span className="hidden sm:inline-flex items-center gap-1 rounded-full bg-emerald-500/15 text-emerald-400 px-2.5 py-0.5 text-[11px] font-semibold">
            <Lock className="h-3 w-3" /> E2EE Vault v{vaultVersion ?? 1}
          </span>
        </div>
        <div className="flex items-center gap-2">
          <span className="hidden md:inline text-xs text-[var(--text-muted)]">{user.email}</span>
          <button
            onClick={() => unlockVault()}
            className="p-2 rounded-lg border border-[var(--border-subtle)] hover:bg-[var(--bg-elevated)]"
            title="Pull & Decrypt Latest Encrypted Vault"
          >
            <RefreshCw className={`h-4 w-4 ${syncingVault ? 'animate-spin' : ''}`} />
          </button>
          <button
            onClick={() => setDark(!dark)}
            className="p-2 rounded-lg border border-[var(--border-subtle)] hover:bg-[var(--bg-elevated)]"
            title="Toggle light/dark theme"
          >
            {dark ? <Sun className="h-4 w-4" /> : <Moon className="h-4 w-4" />}
          </button>
          <button
            onClick={handleLogout}
            className="inline-flex items-center gap-1.5 rounded-lg border border-[var(--border-subtle)] px-2.5 py-1.5 text-xs font-medium hover:bg-[var(--bg-elevated)]"
          >
            <LogOut className="h-3.5 w-3.5" /> Sign Out
          </button>
        </div>
      </header>

      <div className="flex-1 max-w-7xl w-full mx-auto grid grid-cols-1 lg:grid-cols-12 gap-5 p-4 lg:p-6">
        {/* Left Sidebar: Journeys */}
        <aside className="lg:col-span-4 xl:col-span-3 space-y-4">
          <div className="rounded-2xl border border-[var(--border-subtle)] bg-[var(--bg-surface)] p-4 space-y-3">
            <div className="flex items-center justify-between">
              <h2 className="font-bold text-sm">Your Journeys</h2>
              <button
                onClick={() => setShowNewTrip(true)}
                className="inline-flex items-center gap-1 rounded-lg bg-sky-500 hover:bg-sky-400 text-slate-950 px-2.5 py-1.5 text-xs font-semibold cursor-pointer"
              >
                <Plus className="h-3.5 w-3.5" /> New Trip
              </button>
            </div>

            <div className="grid grid-cols-4 gap-1 rounded-xl bg-[var(--bg-elevated)] p-1 text-[11px] font-semibold">
              {(['all', 'upcoming', 'ongoing', 'previous'] as const).map((tab) => (
                <button
                  key={tab}
                  onClick={() => setStatusFilter(tab)}
                  className={`rounded-lg py-1.5 capitalize transition cursor-pointer ${
                    statusFilter === tab ? 'bg-[var(--bg-surface)] shadow-sm text-sky-400' : 'text-[var(--text-muted)]'
                  }`}
                >
                  {tab}
                </button>
              ))}
            </div>

            <div className="space-y-2 max-h-[420px] overflow-y-auto pr-1">
              {filteredJourneys.length === 0 ? (
                <p className="text-xs text-[var(--text-muted)] py-6 text-center">
                  No journeys in your encrypted vault yet. Create one or sync from the Repack Android app.
                </p>
              ) : (
                filteredJourneys.map((j) => {
                  const active = j.id === selectedJourneyId;
                  const jItems = snapshot.journeyItems.filter((i) => i.journeyId === j.id);
                  const home = jItems.filter((i) => i.source === 'home');
                  const packed = home.filter((i) => computeInventory(i).isOutboundFullyPacked).length;
                  const acq = jItems.filter((i) => i.acquiredQty > 0).length;
                  return (
                    <button
                      key={j.id}
                      onClick={() => setSelectedJourneyId(j.id)}
                      className={`w-full text-left rounded-xl border p-3 transition cursor-pointer ${
                        active
                          ? 'border-sky-500/60 bg-sky-500/10'
                          : 'border-[var(--border-subtle)] bg-[var(--bg-elevated)]/50 hover:bg-[var(--bg-elevated)]'
                      }`}
                    >
                      <div className="flex items-center justify-between gap-2">
                        <span className="font-semibold text-sm truncate">{j.name}</span>
                        <span className="text-[10px] uppercase px-2 py-0.5 rounded-full bg-[var(--bg-surface)] text-[var(--text-muted)] font-bold">
                          {j.status}
                        </span>
                      </div>
                      <p className="text-xs text-[var(--text-muted)] mt-1">
                        {j.tripType.replace('_', ' ')} · {packed}/{home.length} packed · {acq} acquired
                      </p>
                    </button>
                  );
                })
              )}
            </div>
          </div>
        </aside>

        {/* Main Workspace */}
        <main className="lg:col-span-8 xl:col-span-9 space-y-4">
          {!selectedJourney ? (
            <div className="rounded-2xl border border-[var(--border-subtle)] bg-[var(--bg-surface)] p-12 text-center space-y-3">
              <img src="/repack-logo.png" alt="Repack" className="h-20 w-20 object-contain mx-auto" />
              <h2 className="text-lg font-bold">Select or Create a Journey</h2>
              <p className="text-sm text-[var(--text-muted)] max-w-md mx-auto">
                Everything in Repack is encrypted client-side with AES-256-GCM before syncing to Neon PostgreSQL—unreadable to the server operator.
              </p>
            </div>
          ) : (
            <>
              <div className="rounded-2xl border border-[var(--border-subtle)] bg-[var(--bg-surface)] p-5">
                <div className="flex flex-wrap items-start justify-between gap-3">
                  <div>
                    <div className="flex items-center gap-2">
                      <h1 className="text-xl font-bold tracking-tight">{selectedJourney.name}</h1>
                      <select
                        value={selectedJourney.status}
                        onChange={(e) =>
                          persistEncryptedSnapshot({
                            ...snapshot,
                            journeys: snapshot.journeys.map((j) =>
                              j.id === selectedJourney.id ? { ...j, status: e.target.value } : j,
                            ),
                          })
                        }
                        className="rounded-lg border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-2 py-1 text-xs font-semibold"
                      >
                        {['planning', 'upcoming', 'ongoing', 'completed', 'cancelled', 'archived'].map((s) => (
                          <option key={s} value={s}>{s.toUpperCase()}</option>
                        ))}
                      </select>
                    </div>
                    <p className="text-xs text-[var(--text-muted)] mt-1">
                      {new Date(selectedJourney.startAt).toLocaleDateString()}
                      {selectedJourney.expectedReturnAt ? ` – ${new Date(selectedJourney.expectedReturnAt).toLocaleDateString()}` : ''}
                      {' · '}Currency: {selectedJourney.currency}
                      {selectedJourney.budgetAmount ? ` · Budget: ${selectedJourney.budgetAmount}` : ''}
                    </p>
                  </div>

                  <div className="flex flex-wrap gap-2">
                    <button
                      onClick={() => setEditingJourney(selectedJourney)}
                      className="rounded-xl border border-[var(--border-subtle)] px-3 py-1.5 text-xs font-semibold hover:border-sky-500"
                    >
                      Edit Trip &amp; Dates
                    </button>
                    <select
                      defaultValue=""
                      onChange={(e) => {
                        if (e.target.value) applyTemplate(e.target.value);
                        e.target.value = '';
                      }}
                      className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-1.5 text-xs font-semibold"
                    >
                      <option value="" disabled>+ Apply Template</option>
                      {BUILT_IN_TEMPLATES.map((t) => (
                        <option key={t.id} value={t.id}>{t.name}</option>
                      ))}
                    </select>
                    <button
                      onClick={() => setShowBulkModal(true)}
                      className="rounded-xl border border-[var(--border-subtle)] px-3 py-1.5 text-xs font-semibold hover:bg-[var(--bg-elevated)]"
                    >
                      Bulk Paste
                    </button>
                    <button
                      onClick={exportCsv}
                      className="inline-flex items-center gap-1 rounded-xl border border-[var(--border-subtle)] px-3 py-1.5 text-xs font-semibold hover:bg-[var(--bg-elevated)]"
                    >
                      <Download className="h-3.5 w-3.5" /> CSV
                    </button>
                  </div>
                </div>

                {/* Progress Strip */}
                <div className="grid grid-cols-1 sm:grid-cols-3 gap-3 mt-4">
                  <div className="rounded-xl bg-[var(--bg-elevated)] p-3.5">
                    <div className="text-[11px] text-[var(--text-muted)] font-semibold">Packing (From Home)</div>
                    <div className="flex items-baseline justify-between mt-1">
                      <span className="text-2xl font-bold tabular-nums">
                        {itemMetrics.packedOut} / {itemMetrics.home.length}
                      </span>
                      <span className="text-lg font-bold tabular-nums text-sky-400">
                        {itemMetrics.home.length === 0 ? 0 : Math.round((itemMetrics.packedOut / itemMetrics.home.length) * 100)}%
                      </span>
                    </div>
                  </div>
                  <div className="rounded-xl bg-[var(--bg-elevated)] p-3.5">
                    <div className="text-[11px] text-[var(--text-muted)] font-semibold">Acquired On-the-Go</div>
                    <div className="flex items-baseline justify-between mt-1">
                      <span className="text-2xl font-bold tabular-nums">{itemMetrics.acq.length}</span>
                      <span className="text-xs text-[var(--text-muted)]">auto-synced to Return</span>
                    </div>
                  </div>
                  <div className="rounded-xl bg-[var(--bg-elevated)] p-3.5">
                    <div className="text-[11px] text-[var(--text-muted)] font-semibold">Return Home Verified</div>
                    <div className="flex items-baseline justify-between mt-1">
                      <span className="text-2xl font-bold tabular-nums">
                        {itemMetrics.verifiedHome} / {itemMetrics.ret.length}
                      </span>
                      <span className="text-lg font-bold tabular-nums text-emerald-400">
                        {itemMetrics.ret.length === 0 ? 0 : Math.round((itemMetrics.verifiedHome / itemMetrics.ret.length) * 100)}%
                      </span>
                    </div>
                  </div>
                </div>

                {/* Secondary Module Pills */}
                <div className="flex flex-wrap gap-2 mt-4 pt-3 border-t border-[var(--border-subtle)]">
                  {[
                    { id: 'bags', label: `Bags (${journeyBags.length})`, icon: Backpack },
                    { id: 'checkpoints', label: `Checkpoints (${journeyCheckpoints.length})`, icon: ClipboardCheck },
                    { id: 'shopping', label: `Pre-Trip Shop (${journeyShopping.length})`, icon: ShoppingCart },
                    { id: 'tasks', label: `Tasks (${journeyTasks.length})`, icon: CheckCircle2 },
                    { id: 'expenses', label: `Expenses (${journeyExpenses.length})`, icon: Wallet },
                    { id: 'privacy', label: 'E2EE Security Proof', icon: ShieldCheck },
                  ].map((m) => {
                    const Icon = m.icon;
                    const active = sidePanel === m.id;
                    return (
                      <button
                        key={m.id}
                        onClick={() => setSidePanel(active ? 'none' : (m.id as typeof sidePanel))}
                        className={`inline-flex items-center gap-1.5 rounded-xl px-3 py-1.5 text-xs font-semibold border transition cursor-pointer ${
                          active
                            ? 'border-sky-500 bg-sky-500/15 text-sky-400'
                            : 'border-[var(--border-subtle)] hover:bg-[var(--bg-elevated)]'
                        }`}
                      >
                        <Icon className="h-3.5 w-3.5" /> {m.label}
                      </button>
                    );
                  })}
                </div>
              </div>

              {sidePanel === 'privacy' && (
                <div className="rounded-2xl border border-emerald-500/30 bg-emerald-500/10 p-5 text-xs space-y-2">
                  <div className="font-bold text-sm text-emerald-400 flex items-center gap-2">
                    <ShieldCheck className="h-4 w-4" /> Zero-Knowledge E2EE Status
                  </div>
                  <p className="text-[var(--text-muted)]">
                    • Cipher: <strong className="text-[var(--text-primary)]">AES-256-GCM</strong> | KDF: <strong className="text-[var(--text-primary)]">PBKDF2-HMAC-SHA256 (100,000 iterations)</strong><br />
                    • Vault Version: <strong className="text-[var(--text-primary)]">v{vaultVersion ?? 1}</strong> | Salt stored: <code className="text-sky-400">{vaultSalt?.slice(0, 12)}...</code><br />
                    • Every mutation is encrypted in your browser before calling <code className="text-sky-400">PUT /api/vault</code>. The server operator cannot read your data.
                  </p>
                </div>
              )}

              {sidePanel !== 'none' && sidePanel !== 'privacy' && (
                <SecondaryModulePanel
                  panel={sidePanel}
                  journey={selectedJourney}
                  snapshot={snapshot}
                  bags={journeyBags}
                  checkpoints={journeyCheckpoints}
                  shopping={journeyShopping}
                  tasks={journeyTasks}
                  expenses={journeyExpenses}
                  onSave={persistEncryptedSnapshot}
                />
              )}

              {/* Core 3-Checklist Switcher */}
              <div className="rounded-2xl border border-[var(--border-subtle)] bg-[var(--bg-surface)] p-5 space-y-4">
                <div className="flex flex-wrap items-center justify-between gap-3">
                  <div className="inline-flex rounded-xl bg-[var(--bg-elevated)] p-1">
                    {[
                      { key: 'packing', label: '1. Packing (From Home)' },
                      { key: 'acquired', label: '2. Acquired On-the-Go' },
                      { key: 'return', label: '3. Return Checklist (Auto)' },
                    ].map((t) => (
                      <button
                        key={t.key}
                        onClick={() => setCoreTab(t.key as typeof coreTab)}
                        className={`px-3.5 py-2 rounded-lg text-xs font-bold transition cursor-pointer ${
                          coreTab === t.key ? 'bg-[var(--bg-surface)] text-sky-400 shadow-sm' : 'text-[var(--text-muted)]'
                        }`}
                      >
                        {t.label}
                      </button>
                    ))}
                  </div>

                  <div className="flex items-center gap-2">
                    <input
                      value={search}
                      onChange={(e) => setSearch(e.target.value)}
                      placeholder="Filter items..."
                      className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-1.5 text-xs outline-none w-44"
                    />
                    <button
                      onClick={() => setHideDone(!hideDone)}
                      className={`rounded-xl border px-3 py-1.5 text-xs font-semibold ${
                        hideDone ? 'border-sky-500 text-sky-400 bg-sky-500/10' : 'border-[var(--border-subtle)]'
                      }`}
                    >
                      {hideDone ? 'Showing Pending' : 'Hide Done'}
                    </button>
                  </div>
                </div>

                {coreTab === 'packing' && (
                  <div className="space-y-3">
                    <form onSubmit={handleQuickAdd} className="flex flex-wrap gap-2">
                      <input
                        value={quickAddName}
                        onChange={(e) => setQuickAddName(e.target.value)}
                        placeholder="Quick add item to pack from home..."
                        className="flex-1 min-w-[200px] rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3.5 py-2.5 text-sm outline-none focus:border-sky-500"
                      />
                      <button
                        type="submit"
                        className="rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 font-semibold px-4 py-2 text-sm cursor-pointer"
                      >
                        Quick Add
                      </button>
                      <button
                        type="button"
                        onClick={() => setShowAddItemModal(true)}
                        className="rounded-xl border border-sky-500/40 bg-sky-500/10 hover:bg-sky-500/20 text-sky-400 font-semibold px-3.5 py-2 text-xs cursor-pointer inline-flex items-center gap-1"
                      >
                        <Plus className="h-3.5 w-3.5" /> Add Item + Split Bags
                      </button>
                    </form>

                    {itemMetrics.home
                      .filter((i) => !search || i.name.toLowerCase().includes(search.toLowerCase()))
                      .filter((i) => !hideDone || !computeInventory(i).isOutboundFullyPacked)
                      .map((item) => {
                        const d = computeInventory(item);
                        return (
                          <div key={item.id} className="flex items-center justify-between gap-3 rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)]/40 p-3">
                            <div className="flex items-center gap-3 min-w-0">
                              <button
                                onClick={() => mutateItem(item.id, 'toggle_outbound')}
                                className={`h-6 w-6 rounded-md border-2 flex items-center justify-center shrink-0 cursor-pointer ${
                                  d.isOutboundFullyPacked
                                    ? 'bg-emerald-500 border-emerald-500 text-white'
                                    : d.isOutboundPartiallyPacked
                                      ? 'border-amber-400 bg-amber-400/20 text-amber-300'
                                      : 'border-[var(--text-muted)]'
                                }`}
                              >
                                {d.isOutboundFullyPacked && <Check className="h-4 w-4" />}
                              </button>
                              <div className="min-w-0">
                                <div className="flex items-center gap-2">
                                  <span className={`font-semibold text-sm ${d.isOutboundFullyPacked ? 'line-through text-[var(--text-muted)]' : ''}`}>
                                    {item.name}
                                  </span>
                                  {item.priority === 'essential' && (
                                    <span className="text-[10px] font-bold px-1.5 py-0.5 rounded bg-red-500/15 text-red-400">Essential</span>
                                  )}
                                </div>
                                <div className="text-xs text-[var(--text-muted)]">
                                  {formatQty(item.packedOutboundQty)} / {formatQty(item.plannedQty, item.unit)} packed · {d.lifecycleLabel}
                                </div>
                              </div>
                            </div>

                            <div className="flex items-center gap-2 shrink-0">
                              {item.plannedQty > 1 && (
                                <div className="flex items-center gap-1 text-xs">
                                  <button onClick={() => mutateItem(item.id, 'set_outbound_qty', { qty: Math.max(0, item.packedOutboundQty - 1) })} className="px-2 py-1 rounded border border-[var(--border-subtle)]">-</button>
                                  <span className="tabular-nums w-10 text-center">{formatQty(item.packedOutboundQty)}/{formatQty(item.plannedQty)}</span>
                                  <button onClick={() => mutateItem(item.id, 'set_outbound_qty', { qty: Math.min(item.plannedQty, item.packedOutboundQty + 1) })} className="px-2 py-1 rounded border border-[var(--border-subtle)]">+</button>
                                </div>
                              )}
                              <button onClick={() => setActiveItemModal(item)} className="rounded-lg border border-[var(--border-subtle)] px-2.5 py-1 text-xs font-semibold hover:bg-[var(--bg-surface)] cursor-pointer">
                                Lifecycle
                              </button>
                            </div>
                          </div>
                        );
                      })}
                  </div>
                )}

                {coreTab === 'acquired' && (
                  <div className="space-y-3">
                    <div className="flex justify-between items-center">
                      <p className="text-xs text-[var(--text-muted)]">
                        Purchases, gifts, souvenirs, food/drinks, or borrowed items acquired during travel.
                      </p>
                      <button
                        onClick={() => setShowAcquireModal(true)}
                        className="inline-flex items-center gap-1 rounded-xl bg-sky-500 hover:bg-sky-400 text-slate-950 font-semibold px-3 py-1.5 text-xs cursor-pointer"
                      >
                        <ShoppingBag className="h-3.5 w-3.5" /> Add Acquired Item
                      </button>
                    </div>
                    {itemMetrics.acq
                      .filter((i) => !search || i.name.toLowerCase().includes(search.toLowerCase()))
                      .map((item) => {
                        const d = computeInventory(item);
                        return (
                          <div key={item.id} className="flex items-center justify-between gap-3 rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)]/40 p-3">
                            <div>
                              <div className="font-semibold text-sm">{item.name}</div>
                              <div className="text-xs text-[var(--text-muted)]">
                                {item.source} · Acquired {formatQty(item.acquiredQty, item.unit)} · Active {formatQty(d.availableActiveQty, item.unit)}
                                {item.purchasePrice != null ? ` · ${item.currency ?? selectedJourney.currency} ${item.purchasePrice}` : ''}
                              </div>
                            </div>
                            <button onClick={() => setActiveItemModal(item)} className="rounded-lg border border-[var(--border-subtle)] px-2.5 py-1 text-xs font-semibold">
                              Consume / Manage
                            </button>
                          </div>
                        );
                      })}
                  </div>
                )}

                {coreTab === 'return' && (
                  <div className="space-y-4">
                    {(itemMetrics.lost.length > 0 || itemMetrics.lent.length > 0) && (
                      <div className="rounded-xl border border-red-500/40 bg-red-500/10 p-3.5 space-y-2">
                        <div className="flex items-center gap-2 text-red-400 font-bold text-xs">
                          <AlertTriangle className="h-4 w-4" /> Unresolved Lost / Lent Items
                        </div>
                        {[...new Set([...itemMetrics.lost, ...itemMetrics.lent])].map((item) => (
                          <div key={item.id} className="flex items-center justify-between text-xs">
                            <span>{item.name} — {item.lostQty > 0 ? `Lost ${formatQty(item.lostQty, item.unit)} ` : ''}{item.lentQty > 0 ? `Lent ${formatQty(item.lentQty, item.unit)}` : ''}</span>
                            <button
                              onClick={() => mutateItem(item.id, item.lostQty > 0 ? 'recovered' : 'recovered_from_borrower', { delta: item.lostQty > 0 ? item.lostQty : item.lentQty })}
                              className="text-emerald-400 font-semibold hover:underline"
                            >
                              {item.lostQty > 0 ? 'Mark Found' : 'Got Back'}
                            </button>
                          </div>
                        ))}
                      </div>
                    )}

                    <div className="space-y-2.5">
                      {itemMetrics.ret
                        .filter((i) => !search || i.name.toLowerCase().includes(search.toLowerCase()))
                        .filter((i) => !hideDone || !computeInventory(i).isVerifiedHomeComplete)
                        .map((item) => {
                          const d = computeInventory(item);
                          return (
                            <div key={item.id} className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)]/40 p-3">
                              <div>
                                <div className="flex items-center gap-2">
                                  <span className={`font-semibold text-sm ${d.isVerifiedHomeComplete ? 'line-through text-[var(--text-muted)]' : ''}`}>{item.name}</span>
                                  <span className="text-xs font-bold tabular-nums text-sky-400">{formatQty(d.returnChecklistQty, item.unit)}</span>
                                </div>
                                <div className="text-xs text-[var(--text-muted)]">{item.source === 'home' ? 'Taken from home' : `Acquired (${item.source})`} · {d.lifecycleLabel}</div>
                              </div>
                              <div className="flex items-center gap-2">
                                <button
                                  onClick={() => mutateItem(item.id, 'toggle_return_packed')}
                                  className={`inline-flex items-center gap-1 rounded-lg border px-2.5 py-1.5 text-xs font-semibold cursor-pointer ${d.isReturnFullyPacked ? 'border-sky-500 bg-sky-500/15 text-sky-400' : 'border-[var(--border-subtle)]'}`}
                                >
                                  <PackageCheck className="h-3.5 w-3.5" />
                                  {d.isReturnFullyPacked ? 'Return Packed' : 'Pack Return'}
                                </button>
                                <button
                                  onClick={() => mutateItem(item.id, 'toggle_verified_home')}
                                  className={`inline-flex items-center gap-1 rounded-lg border px-2.5 py-1.5 text-xs font-semibold cursor-pointer ${d.isVerifiedHomeComplete ? 'border-emerald-500 bg-emerald-500/15 text-emerald-400' : 'border-[var(--border-subtle)]'}`}
                                >
                                  <Home className="h-3.5 w-3.5" />
                                  {d.isVerifiedHomeComplete ? 'Verified Home' : 'Verify Home'}
                                </button>
                                <button onClick={() => setActiveItemModal(item)} className="rounded-lg border border-[var(--border-subtle)] px-2.5 py-1.5 text-xs">
                                  Manage
                                </button>
                              </div>
                            </div>
                          );
                        })}
                    </div>

                    {itemMetrics.depleted.length > 0 && (
                      <div className="pt-3 border-t border-[var(--border-subtle)] space-y-2">
                        <h3 className="text-xs font-bold text-[var(--text-muted)] uppercase">Consumed, Discarded & Cleared ({itemMetrics.depleted.length})</h3>
                        {itemMetrics.depleted.map((item) => (
                          <div key={item.id} className="flex items-center justify-between rounded-xl border border-[var(--border-subtle)] px-3 py-2 text-xs text-[var(--text-muted)]">
                            <span>{item.name} — {computeInventory(item).lifecycleLabel}</span>
                            <button onClick={() => setActiveItemModal(item)} className="text-sky-400 font-semibold hover:underline">History / Undo</button>
                          </div>
                        ))}
                      </div>
                    )}
                  </div>
                )}
              </div>
            </>
          )}
        </main>
      </div>

      {activeItemModal && selectedJourney && (
        <ItemLifecycleModal
          item={activeItemModal}
          events={journeyEvents.filter((e) => e.journeyItemId === activeItemModal.id)}
          bags={journeyBags}
          compartments={snapshot.compartments ?? []}
          onClose={() => setActiveItemModal(null)}
          onAction={(action, extra) => mutateItem(activeItemModal.id, action, extra)}
          onDelete={async () => {
            await persistEncryptedSnapshot({
              ...snapshot,
              journeyItems: snapshot.journeyItems.filter((i) => i.id !== activeItemModal.id),
              itemAllocations: snapshot.itemAllocations.filter((a) => a.journeyItemId !== activeItemModal.id),
            });
            setActiveItemModal(null);
          }}
          onAllocateBag={async (bagId, compartmentId, quantity) => {
            await persistEncryptedSnapshot({
              ...snapshot,
              itemAllocations: [
                ...snapshot.itemAllocations.filter(
                  (a) => !(a.journeyItemId === activeItemModal.id && a.bagId === bagId && (a.compartmentId ?? null) === (compartmentId ?? null)),
                ),
                { id: crypto.randomUUID(), journeyItemId: activeItemModal.id, bagId, compartmentId: compartmentId ?? null, quantity },
              ],
            });
            showToast('Updated bag & compartment assignment');
          }}
        />
      )}

      {(showNewTrip || editingJourney) && (
        <NewJourneyModal
          existing={editingJourney ?? undefined}
          onClose={() => {
            setShowNewTrip(false);
            setEditingJourney(null);
          }}
          onCreated={async (savedJ, initialCheckpoints) => {
            const wasEditing = Boolean(editingJourney);
            setShowNewTrip(false);
            setEditingJourney(null);
            if (wasEditing) {
              await persistEncryptedSnapshot({
                ...snapshot,
                journeys: snapshot.journeys.map((j) => (j.id === savedJ.id ? savedJ : j)),
              });
              showToast('Updated journey details');
            } else {
              await persistEncryptedSnapshot({
                ...snapshot,
                journeys: [savedJ, ...snapshot.journeys],
                checkpoints: [...snapshot.checkpoints, ...initialCheckpoints],
              });
              setSelectedJourneyId(savedJ.id);
            }
          }}
        />
      )}

      {showAddItemModal && selectedJourney && (
        <AddPackingItemModal
          bags={journeyBags}
          compartments={snapshot.compartments ?? []}
          onClose={() => setShowAddItemModal(false)}
          onSave={async (payload) => {
            const now = new Date().toISOString();
            const itemId = crypto.randomUUID();
            const newItem: JourneyItemRow = {
              id: itemId,
              journeyId: selectedJourney.id,
              name: payload.name,
              categoryId: 'cat_misc',
              unit: payload.unit,
              itemType: payload.itemType,
              priority: payload.priority,
              source: 'home',
              returnRequirement: payload.returnRequirement,
              ownerType: 'self',
              isLastMinute: false,
              plannedQty: payload.quantity,
              packedOutboundQty: 0,
              acquiredQty: 0,
              consumedQty: 0,
              discardedQty: 0,
              giftedQty: 0,
              leftBehindQty: 0,
              returnedToOwnerQty: 0,
              lostQty: 0,
              damagedQty: 0,
              lentQty: 0,
              packedReturnQty: 0,
              verifiedHomeQty: 0,
              createdAt: now,
              updatedAt: now,
            };
            const newAllocs: AllocationRow[] = payload.splits.map((s) => ({
              id: crypto.randomUUID(),
              journeyItemId: itemId,
              bagId: s.bagId,
              compartmentId: s.compartmentId ?? null,
              quantity: Math.max(0.01, s.quantity),
            }));
            setShowAddItemModal(false);
            await persistEncryptedSnapshot({
              ...snapshot,
              journeyItems: [...snapshot.journeyItems, newItem],
              itemAllocations: [...snapshot.itemAllocations, ...newAllocs],
            });
          }}
        />
      )}

      {showAcquireModal && selectedJourney && (
        <AcquireItemModal
          currency={selectedJourney.currency}
          bags={journeyBags}
          compartments={snapshot.compartments ?? []}
          onClose={() => setShowAcquireModal(false)}
          onSave={async (payload) => {
            const now = new Date().toISOString();
            const itemId = crypto.randomUUID();
            const qty = Number(payload.quantity) || 1;
            const newItem: JourneyItemRow = {
              id: itemId,
              journeyId: selectedJourney.id,
              name: String(payload.name),
              categoryId: 'cat_souvenirs',
              unit: String(payload.unit ?? 'pieces'),
              itemType: payload.returnRequirement === 'not_required' ? 'consumable' : 'reusable',
              priority: 'normal',
              source: String(payload.source ?? 'purchased'),
              returnRequirement: String(payload.returnRequirement ?? 'must_return'),
              ownerType: payload.source === 'borrowed' ? 'other' : 'self',
              isLastMinute: false,
              plannedQty: 0,
              packedOutboundQty: 0,
              acquiredQty: qty,
              consumedQty: 0,
              discardedQty: 0,
              giftedQty: 0,
              leftBehindQty: 0,
              returnedToOwnerQty: 0,
              lostQty: 0,
              damagedQty: 0,
              lentQty: 0,
              packedReturnQty: 0,
              verifiedHomeQty: 0,
              purchasePrice: payload.purchasePrice != null ? Number(payload.purchasePrice) : null,
              currency: String(payload.currency ?? selectedJourney.currency),
              createdAt: now,
              updatedAt: now,
            };
            const nextExpenses =
              payload.recordExpense && Number(payload.purchasePrice) > 0
                ? [
                    ...snapshot.expenses,
                    {
                      id: crypto.randomUUID(),
                      journeyId: selectedJourney.id,
                      title: newItem.name,
                      category: 'Shopping',
                      phase: 'during_travel',
                      amount: Number(payload.purchasePrice),
                      currency: newItem.currency ?? selectedJourney.currency,
                      spentAt: now,
                    },
                  ]
                : snapshot.expenses;
            const splitsRaw = (payload.splits as Array<{ bagId: string; compartmentId: string | null; quantity: number }>) ?? [];
            const newAllocs: AllocationRow[] = splitsRaw.map((s) => ({
              id: crypto.randomUUID(),
              journeyItemId: itemId,
              bagId: s.bagId,
              compartmentId: s.compartmentId ?? null,
              quantity: Math.max(0.01, s.quantity),
            }));
            setShowAcquireModal(false);
            await persistEncryptedSnapshot({
              ...snapshot,
              journeyItems: [...snapshot.journeyItems, newItem],
              itemAllocations: [...snapshot.itemAllocations, ...newAllocs],
              expenses: nextExpenses,
            });
          }}
        />
      )}

      {showBulkModal && selectedJourney && (
        <BulkPasteModal
          onClose={() => setShowBulkModal(false)}
          onSubmit={async (items) => {
            const now = new Date().toISOString();
            const added: JourneyItemRow[] = items.map((it) => ({
              id: crypto.randomUUID(),
              journeyId: selectedJourney.id,
              name: it.name,
              categoryId: it.categoryId,
              unit: it.unit,
              itemType: 'reusable',
              priority: 'normal',
              source: 'home',
              returnRequirement: 'must_return',
              ownerType: 'self',
              isLastMinute: false,
              plannedQty: it.quantity,
              packedOutboundQty: 0,
              acquiredQty: 0,
              consumedQty: 0,
              discardedQty: 0,
              giftedQty: 0,
              leftBehindQty: 0,
              returnedToOwnerQty: 0,
              lostQty: 0,
              damagedQty: 0,
              lentQty: 0,
              packedReturnQty: 0,
              verifiedHomeQty: 0,
              createdAt: now,
              updatedAt: now,
            }));
            setShowBulkModal(false);
            await persistEncryptedSnapshot({
              ...snapshot,
              journeyItems: [...snapshot.journeyItems, ...added],
            });
          }}
        />
      )}

      {toast && (
        <div className="fixed bottom-4 right-4 z-50 rounded-xl bg-slate-900 border border-sky-500/40 text-white px-4 py-2.5 text-xs font-semibold shadow-xl">
          {toast}
        </div>
      )}
    </div>
  );
}

function SecondaryModulePanel({
  panel,
  journey,
  snapshot,
  bags,
  checkpoints,
  shopping,
  tasks,
  expenses,
  onSave,
}: {
  panel: 'bags' | 'checkpoints' | 'shopping' | 'tasks' | 'expenses';
  journey: JourneyRow;
  snapshot: EncryptedVaultSnapshot;
  bags: BagRow[];
  checkpoints: CheckpointRow[];
  shopping: ShoppingRow[];
  tasks: TaskRow[];
  expenses: ExpenseRow[];
  onSave: (next: EncryptedVaultSnapshot) => Promise<void>;
}) {
  const [textA, setTextA] = useState('');
  const [numA, setNumA] = useState('');
  const [bagCompsInput, setBagCompsInput] = useState('');
  const [bagTypeInput, setBagTypeInput] = useState('Backpack');
  const [editingBagId, setEditingBagId] = useState<string | null>(null);
  const [newCompByBag, setNewCompByBag] = useState<Record<string, string>>({});
  const [editingCompId, setEditingCompId] = useState<string | null>(null);
  const [editingCompName, setEditingCompName] = useState('');
  const [assigningForBag, setAssigningForBag] = useState<{ bagId: string; compartmentId: string | null } | null>(null);
  const [assignItemId, setAssignItemId] = useState('');
  const [assignQty, setAssignQty] = useState('1');
  const [editingAllocId, setEditingAllocId] = useState<string | null>(null);
  const [editAllocBagId, setEditAllocBagId] = useState('');
  const [editAllocCompId, setEditAllocCompId] = useState<string>('');
  const [editAllocQty, setEditAllocQty] = useState('1');

  const allComps = snapshot.compartments ?? [];
  const activeJourneyItems = snapshot.journeyItems.filter(
    (i) => i.journeyId === journey.id && computeInventory(i).availableActiveQty > 1e-6,
  );
  const itemById = new Map(snapshot.journeyItems.map((i) => [i.id, i]));

  const [cpSelective, setCpSelective] = useState(false);
  const [cpSelectiveBagIds, setCpSelectiveBagIds] = useState<string[]>([]);
  const [scopeEditingCpId, setScopeEditingCpId] = useState<string | null>(null);
  const [editingCpId, setEditingCpId] = useState<string | null>(null);
  const [editingCpName, setEditingCpName] = useState('');
  const [dragCpId, setDragCpId] = useState<string | null>(null);

  const resolveItemsForCp = (bagIds?: string[], itemIds?: string[]) => {
    const active = snapshot.journeyItems.filter(
      (i) => i.journeyId === journey.id && computeInventory(i).availableActiveQty > 1e-6,
    );
    const bSet = new Set(bagIds ?? []);
    const iSet = new Set(itemIds ?? []);
    if (bSet.size === 0 && iSet.size === 0) {
      return active.map((item) => ({ item, expectedQty: computeInventory(item).availableActiveQty }));
    }
    const splitByItem = new Map<string, number>();
    for (const a of snapshot.itemAllocations) {
      if (bSet.has(a.bagId)) {
        splitByItem.set(a.journeyItemId, (splitByItem.get(a.journeyItemId) ?? 0) + a.quantity);
      }
    }
    const targets: Array<{ item: JourneyItemRow; expectedQty: number }> = [];
    for (const item of active) {
      const avail = computeInventory(item).availableActiveQty;
      if (iSet.has(item.id)) {
        targets.push({ item, expectedQty: avail });
      } else if (splitByItem.has(item.id)) {
        const splitQty = Math.min(avail, splitByItem.get(item.id)!);
        if (splitQty > 1e-6) {
          targets.push({ item, expectedQty: splitQty });
        }
      }
    }
    return targets;
  };

  return (
    <div className="rounded-2xl border border-[var(--border-subtle)] bg-[var(--bg-surface)] p-5 space-y-4">
      {panel === 'bags' && (
        <>
          <h3 className="font-bold text-sm">Luggage &amp; Compartments (View, Edit, Move &amp; Delete)</h3>
          <div className="flex flex-wrap gap-2">
            <input value={textA} onChange={(e) => setTextA(e.target.value)} placeholder="Bag name (e.g., Suitcase)" className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-1.5 text-xs" />
            <select value={bagTypeInput} onChange={(e) => setBagTypeInput(e.target.value)} className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-2.5 py-1.5 text-xs">
              {['Backpack', 'Suitcase', 'Duffel', 'Laptop Bag', 'Pouch', 'Tote'].map((t) => <option key={t} value={t}>{t}</option>)}
            </select>
            <input value={numA} onChange={(e) => setNumA(e.target.value)} type="number" step="any" placeholder="Max kg (optional)" className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-1.5 text-xs w-32" />
            {!editingBagId && (
              <input value={bagCompsInput} onChange={(e) => setBagCompsInput(e.target.value)} placeholder="Compartments (comma separated)" className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-1.5 text-xs flex-1 min-w-[180px]" />
            )}
            <button
              onClick={() => {
                if (!textA.trim()) return;
                if (editingBagId) {
                  onSave({
                    ...snapshot,
                    bags: snapshot.bags.map((b) =>
                      b.id === editingBagId
                        ? { ...b, name: textA.trim(), bagType: bagTypeInput, maxWeightGrams: numA ? Number(numA) * 1000 : null }
                        : b,
                    ),
                  });
                  setEditingBagId(null);
                } else {
                  const id = crypto.randomUUID();
                  const addedComps: CompartmentRow[] = bagCompsInput
                    .split(',')
                    .map((s) => s.trim())
                    .filter(Boolean)
                    .map((name) => ({ id: crypto.randomUUID(), bagId: id, name }));
                  onSave({
                    ...snapshot,
                    bags: [...snapshot.bags, { id, journeyId: journey.id, name: textA.trim(), bagType: bagTypeInput, maxWeightGrams: numA ? Number(numA) * 1000 : null, isCabin: true, status: 'ok', qrToken: `TC-BAG-${id}` }],
                    compartments: [...allComps, ...addedComps],
                  });
                }
                setTextA('');
                setNumA('');
                setBagCompsInput('');
              }}
              className="rounded-xl bg-sky-500 text-slate-950 font-semibold px-3 py-1.5 text-xs"
            >
              {editingBagId ? 'Save Bag' : 'Add Bag'}
            </button>
            {editingBagId && (
              <button
                onClick={() => {
                  setEditingBagId(null);
                  setTextA('');
                  setNumA('');
                }}
                className="rounded-xl border border-[var(--border-subtle)] px-3 py-1.5 text-xs"
              >
                Cancel
              </button>
            )}
          </div>
          <div className="space-y-3">
            {bags.map((b) => {
              const bagComps = allComps.filter((c) => c.bagId === b.id);
              const bagCompIds = new Set(bagComps.map((c) => c.id));
              const bagAllocs = snapshot.itemAllocations.filter((a) => a.bagId === b.id);
              const generalAllocs = bagAllocs.filter((a) => !a.compartmentId || !bagCompIds.has(a.compartmentId));

              const renderAllocList = (list: AllocationRow[]) =>
                list.length === 0 ? (
                  <div className="text-[11px] text-[var(--text-muted)]">No items assigned here yet.</div>
                ) : (
                  <div className="space-y-1">
                    {list.map((a) => {
                      const item = itemById.get(a.journeyItemId);
                      if (!item) return null;
                      if (editingAllocId === a.id) {
                        const targetComps = allComps.filter((c) => c.bagId === editAllocBagId);
                        return (
                          <div key={a.id} className="flex flex-wrap items-center gap-1.5 py-1 text-xs">
                            <span className="font-semibold">{item.name}:</span>
                            <select
                              value={editAllocBagId}
                              onChange={(e) => {
                                setEditAllocBagId(e.target.value);
                                setEditAllocCompId('');
                              }}
                              className="rounded border border-[var(--border-subtle)] bg-[var(--bg-surface)] px-2 py-0.5 text-[11px]"
                            >
                              {bags.map((bg) => <option key={bg.id} value={bg.id}>{bg.name}</option>)}
                            </select>
                            <select
                              value={editAllocCompId}
                              onChange={(e) => setEditAllocCompId(e.target.value)}
                              className="rounded border border-[var(--border-subtle)] bg-[var(--bg-surface)] px-2 py-0.5 text-[11px]"
                            >
                              <option value="">General (No Compartment)</option>
                              {targetComps.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
                            </select>
                            <input
                              type="number"
                              step="any"
                              value={editAllocQty}
                              onChange={(e) => setEditAllocQty(e.target.value)}
                              className="w-16 rounded border border-[var(--border-subtle)] bg-[var(--bg-surface)] px-2 py-0.5 text-[11px]"
                            />
                            <button
                              onClick={() => {
                                onSave({
                                  ...snapshot,
                                  itemAllocations: snapshot.itemAllocations.map((x) =>
                                    x.id === a.id
                                      ? { ...x, bagId: editAllocBagId, compartmentId: editAllocCompId || null, quantity: Math.max(0.01, Number(editAllocQty) || 1) }
                                      : x,
                                  ),
                                });
                                setEditingAllocId(null);
                              }}
                              className="rounded bg-sky-500 text-slate-950 font-semibold px-2 py-0.5 text-[11px]"
                            >
                              Save
                            </button>
                            <button onClick={() => setEditingAllocId(null)} className="rounded border border-[var(--border-subtle)] px-2 py-0.5 text-[11px]">
                              Cancel
                            </button>
                          </div>
                        );
                      }
                      return (
                        <div key={a.id} className="flex items-center justify-between gap-2 text-xs py-0.5">
                          <span>
                            {item.name} <span className="text-[var(--text-muted)]">({formatQty(a.quantity, item.unit)})</span>
                          </span>
                          <div className="flex items-center gap-1.5">
                            <button
                              onClick={() => {
                                setEditingAllocId(a.id);
                                setEditAllocBagId(a.bagId);
                                setEditAllocCompId(a.compartmentId ?? '');
                                setEditAllocQty(String(a.quantity));
                              }}
                              className="text-[11px] text-sky-400 hover:underline"
                            >
                              Edit / Move
                            </button>
                            <button
                              onClick={() =>
                                onSave({
                                  ...snapshot,
                                  itemAllocations: snapshot.itemAllocations.filter((x) => x.id !== a.id),
                                })
                              }
                              className="text-[11px] text-red-400 hover:underline"
                            >
                              Remove
                            </button>
                          </div>
                        </div>
                      );
                    })}
                  </div>
                );

              return (
                <div key={b.id} className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)]/40 p-3.5 text-xs space-y-2.5">
                  <div className="flex flex-wrap items-center justify-between gap-2">
                    <div>
                      <span className="font-bold text-sm">{b.name}</span>{' '}
                      <span className="text-[var(--text-muted)]">
                        · {b.bagType}{b.maxWeightGrams ? ` · Max ${(b.maxWeightGrams / 1000).toFixed(1)} kg` : ''} · {bagAllocs.length} item(s)
                      </span>
                    </div>
                    <div className="flex items-center gap-2">
                      <button
                        onClick={() => {
                          setEditingBagId(b.id);
                          setTextA(b.name);
                          setBagTypeInput(b.bagType);
                          setNumA(b.maxWeightGrams ? String(b.maxWeightGrams / 1000) : '');
                        }}
                        className="px-2 py-0.5 rounded border border-[var(--border-subtle)] text-[11px] hover:border-sky-500"
                      >
                        Edit Bag
                      </button>
                      <button
                        onClick={() =>
                          onSave({
                            ...snapshot,
                            bags: snapshot.bags.filter((x) => x.id !== b.id),
                            compartments: allComps.filter((c) => c.bagId !== b.id),
                            itemAllocations: snapshot.itemAllocations.filter((a) => a.bagId !== b.id),
                          })
                        }
                        className="px-2 py-0.5 rounded border border-red-500/40 text-red-400 text-[11px]"
                      >
                        Delete Bag
                      </button>
                    </div>
                  </div>

                  {/* Add compartment inline */}
                  <div className="flex flex-wrap gap-1.5">
                    <input
                      value={newCompByBag[b.id] ?? ''}
                      onChange={(e) => setNewCompByBag({ ...newCompByBag, [b.id]: e.target.value })}
                      placeholder="New compartment (e.g., Front Zip)"
                      className="rounded-lg border border-[var(--border-subtle)] bg-[var(--bg-surface)] px-2.5 py-1 text-[11px] flex-1 min-w-[160px]"
                    />
                    <button
                      onClick={() => {
                        const cName = (newCompByBag[b.id] ?? '').trim();
                        if (!cName) return;
                        onSave({
                          ...snapshot,
                          compartments: [...allComps, { id: crypto.randomUUID(), bagId: b.id, name: cName }],
                        });
                        setNewCompByBag({ ...newCompByBag, [b.id]: '' });
                      }}
                      className="rounded-lg border border-[var(--border-subtle)] px-2.5 py-1 text-[11px] font-semibold hover:border-sky-500"
                    >
                      + Compartment
                    </button>
                  </div>

                  {/* Assign item inline picker when open for this bag */}
                  {assigningForBag?.bagId === b.id && activeJourneyItems.length > 0 && (
                    <div className="flex flex-wrap items-center gap-1.5 rounded-lg border border-sky-500/40 bg-sky-500/5 p-2">
                      <select
                        value={assignItemId || activeJourneyItems[0].id}
                        onChange={(e) => setAssignItemId(e.target.value)}
                        className="rounded border border-[var(--border-subtle)] bg-[var(--bg-surface)] px-2 py-1 text-[11px]"
                      >
                        {activeJourneyItems.map((it) => (
                          <option key={it.id} value={it.id}>{it.name} ({formatQty(computeInventory(it).availableActiveQty, it.unit)})</option>
                        ))}
                      </select>
                      <input
                        type="number"
                        step="any"
                        value={assignQty}
                        onChange={(e) => setAssignQty(e.target.value)}
                        className="w-16 rounded border border-[var(--border-subtle)] bg-[var(--bg-surface)] px-2 py-1 text-[11px]"
                        placeholder="Qty"
                      />
                      <button
                        onClick={() => {
                          const targetItemId = assignItemId || activeJourneyItems[0].id;
                          const targetCompId = assigningForBag.compartmentId;
                          onSave({
                            ...snapshot,
                            itemAllocations: [
                              ...snapshot.itemAllocations.filter(
                                (a) => !(a.journeyItemId === targetItemId && a.bagId === b.id && (a.compartmentId ?? null) === targetCompId),
                              ),
                              {
                                id: crypto.randomUUID(),
                                journeyItemId: targetItemId,
                                bagId: b.id,
                                compartmentId: targetCompId,
                                quantity: Math.max(0.01, Number(assignQty) || 1),
                              },
                            ],
                          });
                          setAssigningForBag(null);
                        }}
                        className="rounded bg-sky-500 text-slate-950 font-semibold px-2.5 py-1 text-[11px]"
                      >
                        Put Here
                      </button>
                      <button onClick={() => setAssigningForBag(null)} className="rounded border border-[var(--border-subtle)] px-2 py-1 text-[11px]">
                        Cancel
                      </button>
                    </div>
                  )}

                  {/* Compartment-by-Compartment Breakdown */}
                  <div className="space-y-2">
                    {bagComps.map((c) => {
                      const compAllocs = bagAllocs.filter((a) => a.compartmentId === c.id);
                      return (
                        <div key={c.id} className="rounded-lg border border-[var(--border-subtle)] bg-[var(--bg-surface)] p-2.5 space-y-1.5">
                          <div className="flex flex-wrap items-center justify-between gap-2">
                            {editingCompId === c.id ? (
                              <div className="flex items-center gap-1.5 flex-1">
                                <input
                                  value={editingCompName}
                                  onChange={(e) => setEditingCompName(e.target.value)}
                                  className="rounded border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-2 py-0.5 text-xs flex-1"
                                />
                                <button
                                  onClick={() => {
                                    if (!editingCompName.trim()) return;
                                    onSave({
                                      ...snapshot,
                                      compartments: allComps.map((x) => (x.id === c.id ? { ...x, name: editingCompName.trim() } : x)),
                                    });
                                    setEditingCompId(null);
                                  }}
                                  className="rounded bg-sky-500 text-slate-950 font-semibold px-2 py-0.5 text-[11px]"
                                >
                                  Save
                                </button>
                              </div>
                            ) : (
                              <span className="font-semibold text-xs">{c.name} ({compAllocs.length})</span>
                            )}
                            <div className="flex items-center gap-2">
                              {activeJourneyItems.length > 0 && (
                                <button
                                  onClick={() => {
                                    setAssignItemId(activeJourneyItems[0].id);
                                    setAssignQty('1');
                                    setAssigningForBag({ bagId: b.id, compartmentId: c.id });
                                  }}
                                  className="text-[11px] text-sky-400 hover:underline"
                                >
                                  + Put Item
                                </button>
                              )}
                              <button
                                onClick={() => {
                                  setEditingCompId(c.id);
                                  setEditingCompName(c.name);
                                }}
                                className="text-[11px] text-[var(--text-muted)] hover:underline"
                              >
                                Rename
                              </button>
                              <button
                                onClick={() =>
                                  onSave({
                                    ...snapshot,
                                    compartments: allComps.filter((x) => x.id !== c.id),
                                    itemAllocations: snapshot.itemAllocations.map((a) =>
                                      a.compartmentId === c.id ? { ...a, compartmentId: null } : a,
                                    ),
                                  })
                                }
                                className="text-[11px] text-red-400 hover:underline"
                              >
                                Delete
                              </button>
                            </div>
                          </div>
                          {renderAllocList(compAllocs)}
                        </div>
                      );
                    })}

                    {(generalAllocs.length > 0 || bagComps.length === 0) && (
                      <div className="rounded-lg border border-[var(--border-subtle)] bg-[var(--bg-surface)] p-2.5 space-y-1.5">
                        <div className="flex items-center justify-between gap-2">
                          <span className="font-semibold text-xs">
                            {bagComps.length === 0 ? `Bag Contents (${generalAllocs.length})` : `General / No Compartment (${generalAllocs.length})`}
                          </span>
                          {activeJourneyItems.length > 0 && (
                            <button
                              onClick={() => {
                                setAssignItemId(activeJourneyItems[0].id);
                                setAssignQty('1');
                                setAssigningForBag({ bagId: b.id, compartmentId: null });
                              }}
                              className="text-[11px] text-sky-400 hover:underline"
                            >
                              + Put Item
                            </button>
                          )}
                        </div>
                        {renderAllocList(generalAllocs)}
                      </div>
                    )}
                  </div>
                </div>
              );
            })}
          </div>
        </>
      )}

      {panel === 'checkpoints' && (
        <>
          <h3 className="font-bold text-sm">Repack Checkpoints (Full &amp; Selective Fresh-up Stops)</h3>
          <div className="space-y-2 rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)]/30 p-3">
            <div className="flex flex-wrap gap-2">
              <input value={textA} onChange={(e) => setTextA(e.target.value)} placeholder="e.g., Fresh-up Stop / Leaving Hotel C" className="flex-1 rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-1.5 text-xs" />
              <button
                onClick={() => {
                  if (!textA.trim()) return;
                  const cpId = crypto.randomUUID();
                  const selBags = cpSelective ? cpSelectiveBagIds : [];
                  const matched = resolveItemsForCp(selBags, []);
                  const verifs: VerificationRow[] = matched.map(({ item: i, expectedQty }) => ({
                    id: crypto.randomUUID(),
                    checkpointId: cpId,
                    journeyItemId: i.id,
                    itemNameSnapshot: i.name,
                    expectedQtySnapshot: expectedQty,
                    status: 'pending',
                  }));
                  onSave({
                    ...snapshot,
                    checkpoints: [
                      ...snapshot.checkpoints,
                      {
                        id: cpId,
                        journeyId: journey.id,
                        name: textA.trim(),
                        selectiveBagIds: selBags,
                        selectiveItemIds: [],
                        totalExpectedItemsSnapshot: verifs.length,
                        verifiedItemsSnapshot: 0,
                        missingItemsSnapshot: 0,
                      },
                    ],
                    checkpointVerifications: [...snapshot.checkpointVerifications, ...verifs],
                  });
                  setTextA('');
                  setCpSelective(false);
                  setCpSelectiveBagIds([]);
                }}
                className="rounded-xl bg-sky-500 text-slate-950 font-semibold px-3 py-1.5 text-xs"
              >
                Add Stop at End
              </button>
            </div>
            <label className="flex items-center gap-2 text-xs text-[var(--text-muted)] cursor-pointer">
              <input type="checkbox" checked={cpSelective} onChange={(e) => setCpSelective(e.target.checked)} />
              Selective Repack (Fresh-up stop — verify only opened bags instead of all luggage)
            </label>
            {cpSelective && (
              <div className="flex flex-wrap gap-1.5 pt-1">
                {bags.length === 0 ? (
                  <span className="text-[11px] text-[var(--text-muted)]">No bags yet — add bags in Luggage &amp; Compartments first.</span>
                ) : (
                  bags.map((b) => {
                    const checked = cpSelectiveBagIds.includes(b.id);
                    return (
                      <button
                        type="button"
                        key={b.id}
                        onClick={() =>
                          setCpSelectiveBagIds((prev) => (checked ? prev.filter((id) => id !== b.id) : [...prev, b.id]))
                        }
                        className={`px-2.5 py-1 rounded-lg border text-[11px] ${checked ? 'border-amber-400 bg-amber-400/15 text-amber-300 font-semibold' : 'border-[var(--border-subtle)] text-[var(--text-muted)]'}`}
                      >
                        {checked ? '✓ ' : ''}{b.name}
                      </button>
                    );
                  })
                )}
              </div>
            )}
          </div>
          {checkpoints.map((cp, cpIdx) => {
            const verifs = snapshot.checkpointVerifications.filter((v) => v.checkpointId === cp.id);
            const activeItems = resolveItemsForCp(cp.selectiveBagIds, cp.selectiveItemIds);
            const isSel = (cp.selectiveBagIds?.length ?? 0) > 0 || (cp.selectiveItemIds?.length ?? 0) > 0;
            return (
              <div
                key={cp.id}
                draggable
                onDragStart={() => setDragCpId(cp.id)}
                onDragOver={(e) => e.preventDefault()}
                onDrop={() => {
                  if (!dragCpId || dragCpId === cp.id) return;
                  const allCps = [...snapshot.checkpoints];
                  const fromIdx = allCps.findIndex((c) => c.id === dragCpId);
                  const toIdx = allCps.findIndex((c) => c.id === cp.id);
                  if (fromIdx < 0 || toIdx < 0) return;
                  const [moved] = allCps.splice(fromIdx, 1);
                  allCps.splice(toIdx, 0, moved);
                  setDragCpId(null);
                  onSave({ ...snapshot, checkpoints: allCps });
                }}
                onDragEnd={() => setDragCpId(null)}
                className="space-y-2"
              >
                <div className={`rounded-xl border p-3 space-y-2 ${dragCpId === cp.id ? 'border-sky-500 opacity-75' : 'border-[var(--border-subtle)]'}`}>
                  <div className="flex flex-wrap items-center justify-between gap-2 text-xs font-bold">
                    <div className="flex items-center gap-2">
                      <span className="cursor-grab text-[var(--text-muted)]" title="Drag to reorder">⋮⋮</span>
                      {editingCpId === cp.id ? (
                        <div className="flex items-center gap-1.5">
                          <input
                            value={editingCpName}
                            onChange={(e) => setEditingCpName(e.target.value)}
                            className="rounded border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-2 py-0.5 text-xs font-normal"
                          />
                          <button
                            onClick={() => {
                              if (!editingCpName.trim()) return;
                              onSave({
                                ...snapshot,
                                checkpoints: snapshot.checkpoints.map((c) =>
                                  c.id === cp.id ? { ...c, name: editingCpName.trim() } : c,
                                ),
                              });
                              setEditingCpId(null);
                            }}
                            className="px-2 py-0.5 rounded bg-sky-500 text-slate-950 text-[11px]"
                          >
                            Save
                          </button>
                          <button onClick={() => setEditingCpId(null)} className="px-2 py-0.5 rounded border border-[var(--border-subtle)] text-[11px] font-normal">
                            Cancel
                          </button>
                        </div>
                      ) : (
                        <span>#{cpIdx + 1} · {cp.name}</span>
                      )}
                      {isSel && (
                        <span className="px-1.5 py-0.5 rounded bg-amber-500/15 text-amber-300 text-[10px] font-semibold">
                          Fresh-up / Selective ({cp.selectiveBagIds?.length ?? 0} bag{(cp.selectiveBagIds?.length ?? 0) === 1 ? '' : 's'})
                        </span>
                      )}
                    </div>
                    <div className="flex items-center gap-1.5">
                      <span className="text-[var(--text-muted)] font-normal">
                        {verifs.filter((v) => v.status === 'verified').length}/{verifs.length} verified
                      </span>
                      <button
                        onClick={() => {
                          setEditingCpId(cp.id);
                          setEditingCpName(cp.name);
                          setScopeEditingCpId(cp.id);
                        }}
                        className="px-2 py-0.5 rounded border border-[var(--border-subtle)] text-[11px] font-semibold hover:border-sky-500"
                      >
                        Edit Stop
                      </button>
                      {!cp.completedAt && (
                        <>
                          <button
                            onClick={() => setScopeEditingCpId(scopeEditingCpId === cp.id ? null : cp.id)}
                            className="px-2 py-0.5 rounded border border-amber-500/40 text-amber-300 text-[11px] font-semibold"
                          >
                            {scopeEditingCpId === cp.id ? 'Done Scope' : 'Opened Bags'}
                          </button>
                          <button
                            onClick={() => {
                              // Sync items matching full or selective scope (respecting split allocations)
                              const existingByItem = new Map(verifs.map((v) => [v.journeyItemId, v]));
                              const nextVerifsForCp: VerificationRow[] = activeItems.map(({ item: it, expectedQty }) => {
                                const old = existingByItem.get(it.id);
                                return old
                                  ? { ...old, expectedQtySnapshot: expectedQty }
                                  : { id: crypto.randomUUID(), checkpointId: cp.id, journeyItemId: it.id, itemNameSnapshot: it.name, expectedQtySnapshot: expectedQty, status: 'pending' };
                              });
                              onSave({
                                ...snapshot,
                                checkpointVerifications: [
                                  ...snapshot.checkpointVerifications.filter((v) => v.checkpointId !== cp.id),
                                  ...nextVerifsForCp,
                                ],
                              });
                            }}
                            className="px-2 py-0.5 rounded border border-[var(--border-subtle)] text-[11px] font-semibold hover:border-sky-500"
                          >
                            Sync Items
                          </button>
                          <button
                            onClick={() =>
                              onSave({
                                ...snapshot,
                                checkpointVerifications: snapshot.checkpointVerifications.map((v) =>
                                  v.checkpointId === cp.id && v.status === 'pending' ? { ...v, status: 'verified' } : v,
                                ),
                              })
                            }
                            className="px-2 py-0.5 rounded border border-emerald-500/40 text-emerald-400 text-[11px] font-semibold"
                          >
                            Verify All
                          </button>
                          <button
                            onClick={() =>
                              onSave({
                                ...snapshot,
                                checkpoints: snapshot.checkpoints.map((c) =>
                                  c.id === cp.id ? { ...c, completedAt: new Date().toISOString() } : c,
                                ),
                              })
                            }
                            className="px-2 py-0.5 rounded bg-sky-500 text-slate-950 text-[11px] font-semibold"
                          >
                            Complete
                          </button>
                        </>
                      )}
                      {cpIdx > 0 && (
                        <button
                          onClick={() => {
                            const prev = checkpoints[cpIdx - 1];
                            const allCps = [...snapshot.checkpoints];
                            const i1 = allCps.findIndex((c) => c.id === prev.id);
                            const i2 = allCps.findIndex((c) => c.id === cp.id);
                            [allCps[i1], allCps[i2]] = [allCps[i2], allCps[i1]];
                            onSave({ ...snapshot, checkpoints: allCps });
                          }}
                          className="px-1.5 py-0.5 rounded border border-[var(--border-subtle)] text-[11px]"
                          title="Move up"
                        >
                          ↑
                        </button>
                      )}
                      {cpIdx < checkpoints.length - 1 && (
                        <button
                          onClick={() => {
                            const next = checkpoints[cpIdx + 1];
                            const allCps = [...snapshot.checkpoints];
                            const i1 = allCps.findIndex((c) => c.id === cp.id);
                            const i2 = allCps.findIndex((c) => c.id === next.id);
                            [allCps[i1], allCps[i2]] = [allCps[i2], allCps[i1]];
                            onSave({ ...snapshot, checkpoints: allCps });
                          }}
                          className="px-1.5 py-0.5 rounded border border-[var(--border-subtle)] text-[11px]"
                          title="Move down"
                        >
                          ↓
                        </button>
                      )}
                      <button
                        onClick={() =>
                          onSave({
                            ...snapshot,
                            checkpoints: snapshot.checkpoints.filter((c) => c.id !== cp.id),
                            checkpointVerifications: snapshot.checkpointVerifications.filter((v) => v.checkpointId !== cp.id),
                          })
                        }
                        className="px-1.5 py-0.5 rounded border border-red-500/40 text-red-400 text-[11px]"
                        title="Remove checkpoint"
                      >
                        Remove
                      </button>
                    </div>
                  </div>
                  {scopeEditingCpId === cp.id && !cp.completedAt && (
                    <div className="rounded-lg border border-amber-500/30 bg-amber-500/5 p-2.5 space-y-2">
                      <div className="text-[11px] font-semibold text-amber-300">
                        Selective Repack — select opened bags (leave all unchecked for Full Repack):
                      </div>
                      <div className="flex flex-wrap gap-1.5">
                        {bags.map((b) => {
                          const currentBags = cp.selectiveBagIds ?? [];
                          const isSelected = currentBags.includes(b.id);
                          return (
                            <button
                              key={b.id}
                              onClick={() => {
                                const nextBags = isSelected
                                  ? currentBags.filter((id) => id !== b.id)
                                  : [...currentBags, b.id];
                                const nextMatched = resolveItemsForCp(nextBags, cp.selectiveItemIds);
                                const existingByItem = new Map(verifs.map((v) => [v.journeyItemId, v]));
                                const nextVerifsForCp: VerificationRow[] = nextMatched.map(({ item: it, expectedQty }) => {
                                  const old = existingByItem.get(it.id);
                                  return old
                                    ? { ...old, expectedQtySnapshot: expectedQty }
                                    : { id: crypto.randomUUID(), checkpointId: cp.id, journeyItemId: it.id, itemNameSnapshot: it.name, expectedQtySnapshot: expectedQty, status: 'pending' };
                                });
                                onSave({
                                  ...snapshot,
                                  checkpoints: snapshot.checkpoints.map((c) =>
                                    c.id === cp.id ? { ...c, selectiveBagIds: nextBags } : c,
                                  ),
                                  checkpointVerifications: [
                                    ...snapshot.checkpointVerifications.filter((v) => v.checkpointId !== cp.id),
                                    ...nextVerifsForCp,
                                  ],
                                });
                              }}
                              className={`px-2 py-0.5 rounded border text-[11px] ${isSelected ? 'border-amber-400 bg-amber-400/20 text-amber-200 font-semibold' : 'border-[var(--border-subtle)] text-[var(--text-muted)]'}`}
                            >
                              {isSelected ? '✓ ' : ''}{b.name}
                            </button>
                          );
                        })}
                        {(cp.selectiveBagIds?.length ?? 0) > 0 && (
                          <button
                            onClick={() => {
                              const nextMatched = resolveItemsForCp([], []);
                              const existingByItem = new Map(verifs.map((v) => [v.journeyItemId, v]));
                              const nextVerifsForCp: VerificationRow[] = nextMatched.map(({ item: it, expectedQty }) => {
                                const old = existingByItem.get(it.id);
                                return old
                                  ? { ...old, expectedQtySnapshot: expectedQty }
                                  : { id: crypto.randomUUID(), checkpointId: cp.id, journeyItemId: it.id, itemNameSnapshot: it.name, expectedQtySnapshot: expectedQty, status: 'pending' };
                              });
                              onSave({
                                ...snapshot,
                                checkpoints: snapshot.checkpoints.map((c) =>
                                  c.id === cp.id ? { ...c, selectiveBagIds: [], selectiveItemIds: [] } : c,
                                ),
                                checkpointVerifications: [
                                  ...snapshot.checkpointVerifications.filter((v) => v.checkpointId !== cp.id),
                                  ...nextVerifsForCp,
                                ],
                              });
                            }}
                            className="px-2 py-0.5 rounded border border-sky-500/40 text-sky-400 text-[11px]"
                          >
                            Switch to Full Repack
                          </button>
                        )}
                      </div>
                    </div>
                  )}
                  {verifs.map((v) => {
                    const itemObj = itemById.get(v.journeyItemId);
                    const totalAvail = itemObj ? computeInventory(itemObj).availableActiveQty : null;
                    const itemAllocs = snapshot.itemAllocations.filter((a) => a.journeyItemId === v.journeyItemId);
                    const splitSummary = itemAllocs
                      .map((a) => {
                        const bName = bags.find((b) => b.id === a.bagId)?.name ?? 'Bag';
                        const cName = a.compartmentId ? allComps.find((c) => c.id === a.compartmentId)?.name : null;
                        return `${cName ? `${bName} (${cName})` : bName}: ${formatQty(a.quantity)}`;
                      })
                      .join(' · ');
                    const showTotal = totalAvail != null && Math.abs(totalAvail - v.expectedQtySnapshot) > 1e-6;
                    return (
                      <div key={v.id} className="flex items-start justify-between gap-2 text-xs">
                        <div>
                          <div>
                            {v.itemNameSnapshot} ({formatQty(v.expectedQtySnapshot, itemObj?.unit)}
                            {showTotal ? ` of ${formatQty(totalAvail, itemObj?.unit)} total` : ''})
                          </div>
                          {splitSummary && <div className="text-[11px] text-sky-400">{splitSummary}</div>}
                        </div>
                        <div className="flex gap-1 shrink-0">
                          {(['verified', 'missing', 'pending'] as const).map((st) => (
                            <button
                              key={st}
                              disabled={Boolean(cp.completedAt)}
                              onClick={() =>
                                onSave({
                                  ...snapshot,
                                  checkpointVerifications: snapshot.checkpointVerifications.map((x) => (x.id === v.id ? { ...x, status: st } : x)),
                                })
                              }
                              className={`px-2 py-0.5 rounded border text-[11px] ${v.status === st ? 'border-sky-500 bg-sky-500/20 text-sky-400 font-bold' : 'border-[var(--border-subtle)]'}`}
                            >
                              {st}
                            </button>
                          ))}
                        </div>
                      </div>
                    );
                  })}
                </div>
                <div className="flex justify-center">
                  <button
                    onClick={() => {
                      const stopName = window.prompt(
                        cpIdx < checkpoints.length - 1
                          ? `Insert checkpoint between #${cpIdx + 1} (${cp.name}) and #${cpIdx + 2}:`
                          : `Add stop after #${cpIdx + 1} (${cp.name}):`,
                        `Repack: Stop ${cpIdx + 1}.5`,
                      );
                      if (!stopName?.trim()) return;
                      const cpId = crypto.randomUUID();
                      const fullTargets = resolveItemsForCp([], []);
                      const verifsForNew: VerificationRow[] = fullTargets.map(({ item: it, expectedQty }) => ({
                        id: crypto.randomUUID(),
                        checkpointId: cpId,
                        journeyItemId: it.id,
                        itemNameSnapshot: it.name,
                        expectedQtySnapshot: expectedQty,
                        status: 'pending',
                      }));
                      const allCps = [...snapshot.checkpoints];
                      const insertGlobalIdx = allCps.findIndex((c) => c.id === cp.id) + 1;
                      allCps.splice(insertGlobalIdx, 0, {
                        id: cpId,
                        journeyId: journey.id,
                        name: stopName.trim(),
                        totalExpectedItemsSnapshot: verifsForNew.length,
                        verifiedItemsSnapshot: 0,
                        missingItemsSnapshot: 0,
                      });
                      onSave({
                        ...snapshot,
                        checkpoints: allCps,
                        checkpointVerifications: [...snapshot.checkpointVerifications, ...verifsForNew],
                      });
                    }}
                    className="text-[11px] text-[var(--text-muted)] hover:text-sky-400 font-semibold py-0.5"
                  >
                    + Insert stop {cpIdx < checkpoints.length - 1 ? `between #${cpIdx + 1} & #${cpIdx + 2}` : 'here'}
                  </button>
                </div>
              </div>
            );
          })}
        </>
      )}

      {panel === 'shopping' && (
        <>
          <h3 className="font-bold text-sm">Pre-Travel Shopping List</h3>
          <div className="flex gap-2">
            <input value={textA} onChange={(e) => setTextA(e.target.value)} placeholder="Item to buy before trip..." className="flex-1 rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-1.5 text-xs" />
            <button
              onClick={() => {
                if (!textA.trim()) return;
                onSave({
                  ...snapshot,
                  shoppingItems: [...snapshot.shoppingItems, { id: crypto.randomUUID(), journeyId: journey.id, name: textA.trim(), quantity: 1, unit: 'pieces', isPurchased: false, movedToPacking: false }],
                });
                setTextA('');
              }}
              className="rounded-xl bg-sky-500 text-slate-950 font-semibold px-3 py-1.5 text-xs"
            >
              Add
            </button>
          </div>
          {shopping.map((s) => (
            <div key={s.id} className="flex items-center justify-between text-xs border-b border-[var(--border-subtle)] py-2">
              <span className={s.isPurchased ? 'line-through text-[var(--text-muted)]' : ''}>{s.name} ({formatQty(s.quantity, s.unit)})</span>
              {!s.isPurchased && (
                <button
                  onClick={() => {
                    const newItemId = crypto.randomUUID();
                    const packingItem: JourneyItemRow = {
                      id: newItemId,
                      journeyId: journey.id,
                      name: s.name,
                      categoryId: 'cat_misc',
                      unit: s.unit,
                      itemType: 'reusable',
                      priority: 'normal',
                      source: 'home',
                      returnRequirement: 'must_return',
                      ownerType: 'self',
                      isLastMinute: false,
                      plannedQty: s.quantity,
                      packedOutboundQty: 0,
                      acquiredQty: 0,
                      consumedQty: 0,
                      discardedQty: 0,
                      giftedQty: 0,
                      leftBehindQty: 0,
                      returnedToOwnerQty: 0,
                      lostQty: 0,
                      damagedQty: 0,
                      lentQty: 0,
                      packedReturnQty: 0,
                      verifiedHomeQty: 0,
                    };
                    onSave({
                      ...snapshot,
                      shoppingItems: snapshot.shoppingItems.map((x) => (x.id === s.id ? { ...x, isPurchased: true, movedToPacking: true, linkedJourneyItemId: newItemId } : x)),
                      journeyItems: [...snapshot.journeyItems, packingItem],
                    });
                  }}
                  className="text-emerald-400 font-semibold hover:underline"
                >
                  Mark Bought & Move to Packing
                </button>
              )}
            </div>
          ))}
        </>
      )}

      {panel === 'tasks' && (
        <>
          <h3 className="font-bold text-sm">Pre-Departure & Post-Travel Tasks</h3>
          <div className="flex gap-2">
            <input value={textA} onChange={(e) => setTextA(e.target.value)} placeholder="e.g., Download offline maps..." className="flex-1 rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-1.5 text-xs" />
            <button
              onClick={() => {
                if (!textA.trim()) return;
                onSave({
                  ...snapshot,
                  journeyTasks: [...snapshot.journeyTasks, { id: crypto.randomUUID(), journeyId: journey.id, title: textA.trim(), phase: 'pre_departure', isCompleted: false }],
                });
                setTextA('');
              }}
              className="rounded-xl bg-sky-500 text-slate-950 font-semibold px-3 py-1.5 text-xs"
            >
              Add Task
            </button>
          </div>
          {tasks.map((t) => (
            <label key={t.id} className="flex items-center gap-2 text-xs py-1 cursor-pointer">
              <input
                type="checkbox"
                checked={t.isCompleted}
                onChange={() =>
                  onSave({
                    ...snapshot,
                    journeyTasks: snapshot.journeyTasks.map((x) => (x.id === t.id ? { ...x, isCompleted: !x.isCompleted } : x)),
                  })
                }
              />
              <span className={t.isCompleted ? 'line-through text-[var(--text-muted)]' : ''}>{t.title}</span>
            </label>
          ))}
        </>
      )}

      {panel === 'expenses' && (
        <>
          <h3 className="font-bold text-sm">
            Trip Expenses (Total: {journey.currency} {expenses.reduce((s, e) => s + e.amount, 0).toFixed(2)})
          </h3>
          <div className="flex flex-wrap gap-2">
            <input value={textA} onChange={(e) => setTextA(e.target.value)} placeholder="Expense title" className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-1.5 text-xs" />
            <input value={numA} onChange={(e) => setNumA(e.target.value)} type="number" placeholder="Amount" className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-1.5 text-xs w-28" />
            <button
              onClick={() => {
                if (!textA.trim() || !(Number(numA) > 0)) return;
                onSave({
                  ...snapshot,
                  expenses: [...snapshot.expenses, { id: crypto.randomUUID(), journeyId: journey.id, title: textA.trim(), category: 'Shopping', phase: 'during_travel', amount: Number(numA), currency: journey.currency, spentAt: new Date().toISOString() }],
                });
                setTextA('');
                setNumA('');
              }}
              className="rounded-xl bg-sky-500 text-slate-950 font-semibold px-3 py-1.5 text-xs"
            >
              Record
            </button>
          </div>
          {expenses.map((e) => (
            <div key={e.id} className="flex justify-between text-xs border-b border-[var(--border-subtle)] py-1.5">
              <span>{e.title} ({e.category})</span>
              <span className="font-bold tabular-nums">{e.currency} {e.amount.toFixed(2)}</span>
            </div>
          ))}
        </>
      )}
    </div>
  );
}

function ItemLifecycleModal({
  item,
  events,
  bags,
  compartments,
  onClose,
  onAction,
  onDelete,
  onAllocateBag,
}: {
  item: JourneyItemRow;
  events: EventRow[];
  bags: BagRow[];
  compartments: CompartmentRow[];
  onClose: () => void;
  onAction: (action: string, extra?: Record<string, unknown>) => Promise<void>;
  onDelete: () => Promise<void>;
  onAllocateBag: (bagId: string, compartmentId: string | null, qty: number) => Promise<void>;
}) {
  const d = computeInventory(item);
  const [qty, setQty] = useState('1');
  const [person, setPerson] = useState('');
  const [bagId, setBagId] = useState(bags[0]?.id ?? '');
  const [compartmentId, setCompartmentId] = useState('');
  const bagComps = compartments.filter((c) => c.bagId === bagId);

  return (
    <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4">
      <div className="w-full max-w-lg rounded-2xl border border-[var(--border-subtle)] bg-[var(--bg-surface)] p-5 space-y-4 max-h-[90vh] overflow-y-auto">
        <div className="flex justify-between items-start">
          <div>
            <h3 className="font-bold text-lg">{item.name}</h3>
            <p className="text-xs text-[var(--text-muted)]">
              Taken: {formatQty(d.totalAcquiredInventory, item.unit)} · In hand: {formatQty(d.inHandQty, item.unit)} · Return: {formatQty(d.returnChecklistQty, item.unit)}
            </p>
          </div>
          <button onClick={onClose} className="text-xs px-2 py-1 rounded border border-[var(--border-subtle)]">Close</button>
        </div>

        <div className="grid grid-cols-2 gap-2">
          <input type="number" step="any" value={qty} onChange={(e) => setQty(e.target.value)} placeholder="Qty" className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-xs" />
          <input value={person} onChange={(e) => setPerson(e.target.value)} placeholder="Person (for lend)" className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-xs" />
        </div>

        <div className="flex flex-wrap gap-1.5">
          {[
            { a: 'consumed', label: 'Consume' },
            { a: 'discarded', label: 'Discard / Waste' },
            { a: 'gifted', label: 'Gift' },
            { a: 'lent', label: 'Lend' },
            { a: 'lost', label: 'Mark Lost' },
            { a: 'left_behind', label: 'Leave Behind' },
            ...(item.source === 'borrowed' ? [{ a: 'returned_to_owner', label: 'Return to Owner' }] : []),
            ...(item.lostQty > 0 ? [{ a: 'recovered', label: 'Recover Lost' }] : []),
            ...(item.lentQty > 0 ? [{ a: 'recovered_from_borrower', label: 'Get Back Lent' }] : []),
            { a: 'acquire_more', label: '+ Acquired More' },
          ].map((btn) => (
            <button
              key={btn.a}
              onClick={() => onAction(btn.a, { delta: Number(qty) || 1, personName: person })}
              className="rounded-lg border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-2.5 py-1.5 text-xs font-semibold hover:border-sky-500 cursor-pointer"
            >
              {btn.label}
            </button>
          ))}
        </div>

        {bags.length > 0 && (
          <div className="flex flex-wrap gap-2 items-center pt-2 border-t border-[var(--border-subtle)]">
            <select
              value={bagId}
              onChange={(e) => {
                setBagId(e.target.value);
                setCompartmentId('');
              }}
              className="flex-1 rounded-lg border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-2.5 py-1.5 text-xs"
            >
              {bags.map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
            </select>
            <select
              value={compartmentId}
              onChange={(e) => setCompartmentId(e.target.value)}
              className="flex-1 rounded-lg border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-2.5 py-1.5 text-xs"
            >
              <option value="">General (No Compartment)</option>
              {bagComps.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
            </select>
            <button onClick={() => bagId && onAllocateBag(bagId, compartmentId || null, Number(qty) || 1)} className="rounded-lg border border-[var(--border-subtle)] px-3 py-1.5 text-xs font-semibold">Assign to Bag</button>
          </div>
        )}

        <div className="pt-2 border-t border-[var(--border-subtle)] space-y-1.5">
          <div className="text-xs font-bold">Audit History</div>
          {events.map((ev) => (
            <div key={ev.id} className="flex items-center justify-between text-xs text-[var(--text-muted)]">
              <span className={ev.isReversed ? 'line-through' : ''}>{ev.note ?? ev.eventType}</span>
              {!ev.isReversed && ev.eventType !== 'created' && ev.eventType !== 'undo' && (
                <button onClick={() => onAction('undo_event', { eventId: ev.id })} className="inline-flex items-center gap-1 text-sky-400 hover:underline">
                  <Undo2 className="h-3 w-3" /> Undo
                </button>
              )}
            </div>
          ))}
        </div>

        <div className="pt-2 border-t border-[var(--border-subtle)] flex justify-end">
          <button onClick={onDelete} className="inline-flex items-center gap-1 text-xs text-red-400 font-semibold hover:underline">
            <Trash2 className="h-3.5 w-3.5" /> Permanently Delete
          </button>
        </div>
      </div>
    </div>
  );
}

function NewJourneyModal({
  existing,
  onClose,
  onCreated,
}: {
  existing?: JourneyRow;
  onClose: () => void;
  onCreated: (j: JourneyRow, initialCheckpoints: CheckpointRow[]) => Promise<void>;
}) {
  const [name, setName] = useState(existing?.name ?? '');
  const [tripType, setTripType] = useState(existing?.tripType ?? 'iv_tour');
  const [customTripType, setCustomTripType] = useState(existing?.customTripType ?? '');
  const [status, setStatus] = useState(existing?.status ?? 'upcoming');
  const [destinations, setDestinations] = useState('');
  const [autoCheckpoints, setAutoCheckpoints] = useState(true);
  const [startAt, setStartAt] = useState((existing?.startAt ?? new Date().toISOString()).slice(0, 10));
  const [returnAt, setReturnAt] = useState(existing?.expectedReturnAt ? existing.expectedReturnAt.slice(0, 10) : '');
  const [currency, setCurrency] = useState(existing?.currency ?? 'INR');
  const [budget, setBudget] = useState(existing?.budgetAmount != null ? String(existing.budgetAmount) : '');
  const [expenseTrackingEnabled, setExpenseTrackingEnabled] = useState(existing?.expenseTrackingEnabled ?? true);
  const [notes, setNotes] = useState(existing?.notes ?? '');

  return (
    <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4">
      <form
        onSubmit={(e) => {
          e.preventDefault();
          if (!name.trim()) return;
          const now = new Date().toISOString();
          const journeyId = existing?.id ?? crypto.randomUUID();
          const stops = destinations
            .split(',')
            .map((s) => s.trim())
            .filter(Boolean);
          const initialCheckpoints: CheckpointRow[] =
            !existing && autoCheckpoints
              ? [
                  {
                    id: crypto.randomUUID(),
                    journeyId,
                    name: 'Before leaving home',
                    totalExpectedItemsSnapshot: 0,
                    verifiedItemsSnapshot: 0,
                    missingItemsSnapshot: 0,
                  },
                  ...stops.map((stop) => ({
                    id: crypto.randomUUID(),
                    journeyId,
                    name: `Repack: Leaving ${stop}`,
                    totalExpectedItemsSnapshot: 0,
                    verifiedItemsSnapshot: 0,
                    missingItemsSnapshot: 0,
                  })),
                  {
                    id: crypto.randomUUID(),
                    journeyId,
                    name: 'After arriving home',
                    totalExpectedItemsSnapshot: 0,
                    verifiedItemsSnapshot: 0,
                    missingItemsSnapshot: 0,
                  },
                ]
              : [];
          onCreated(
            {
              id: journeyId,
              name: name.trim(),
              tripType,
              customTripType: tripType === 'custom' ? customTripType.trim() || null : null,
              status,
              startAt: new Date(startAt).toISOString(),
              expectedReturnAt: returnAt ? new Date(returnAt).toISOString() : null,
              currency: currency.trim() || 'INR',
              budgetAmount: budget.trim() ? Number(budget) : null,
              expenseTrackingEnabled,
              notes: notes.trim() || null,
              createdAt: existing?.createdAt ?? now,
              updatedAt: now,
            },
            initialCheckpoints,
          );
        }}
        className="w-full max-w-md rounded-2xl border border-[var(--border-subtle)] bg-[var(--bg-surface)] p-5 space-y-3 max-h-[90vh] overflow-y-auto"
      >
        <h3 className="font-bold text-lg">{existing ? 'Edit Trip Dates & Details' : 'Create New Journey'}</h3>
        <input required value={name} onChange={(e) => setName(e.target.value)} placeholder="Trip name (e.g., North India IV)" className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-sm" />
        <select value={tripType} onChange={(e) => setTripType(e.target.value)} className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-sm">
          {TRIP_TYPES.map((t) => <option key={t.key} value={t.key}>{t.label}</option>)}
        </select>
        {tripType === 'custom' && (
          <input value={customTripType} onChange={(e) => setCustomTripType(e.target.value)} placeholder="Custom travel type" className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-xs" />
        )}
        {!existing && (
          <>
            <input
              value={destinations}
              onChange={(e) => setDestinations(e.target.value)}
              placeholder="Hotels / stops (comma-separated, e.g. Hotel B, Resort C, Camp D)"
              className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-xs"
            />
            <label className="flex items-center gap-2 text-xs text-[var(--text-muted)]">
              <input type="checkbox" checked={autoCheckpoints} onChange={(e) => setAutoCheckpoints(e.target.checked)} />
              Auto-create repack checkpoints for home &amp; each hotel/stop
            </label>
          </>
        )}
        <div className="grid grid-cols-2 gap-2">
          <div>
            <label className="block text-[11px] text-[var(--text-muted)] mb-1">Start date</label>
            <input type="date" value={startAt} onChange={(e) => setStartAt(e.target.value)} className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-xs" />
          </div>
          <div>
            <label className="block text-[11px] text-[var(--text-muted)] mb-1">Return date</label>
            <input type="date" value={returnAt} onChange={(e) => setReturnAt(e.target.value)} className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-xs" />
          </div>
        </div>
        <div className="grid grid-cols-3 gap-2">
          <select value={status} onChange={(e) => setStatus(e.target.value)} className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-2.5 py-2 text-xs">
            {['planning', 'upcoming', 'ongoing', 'completed'].map((s) => <option key={s} value={s}>{s.toUpperCase()}</option>)}
          </select>
          <input value={currency} onChange={(e) => setCurrency(e.target.value.toUpperCase())} placeholder="Currency" className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-2.5 py-2 text-xs" />
          <input type="number" step="any" value={budget} onChange={(e) => setBudget(e.target.value)} placeholder="Budget" className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-2.5 py-2 text-xs" />
        </div>
        <label className="flex items-center gap-2 text-xs text-[var(--text-muted)]">
          <input type="checkbox" checked={expenseTrackingEnabled} onChange={(e) => setExpenseTrackingEnabled(e.target.checked)} />
          Enable expense tracking
        </label>
        <textarea rows={2} value={notes} onChange={(e) => setNotes(e.target.value)} placeholder="Trip notes (optional)" className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] p-2.5 text-xs" />
        <div className="flex justify-end gap-2 pt-2">
          <button type="button" onClick={onClose} className="px-3 py-1.5 text-xs rounded-lg border border-[var(--border-subtle)]">Cancel</button>
          <button type="submit" className="px-4 py-1.5 text-xs rounded-lg bg-sky-500 text-slate-950 font-semibold">{existing ? 'Save Changes' : 'Create'}</button>
        </div>
      </form>
    </div>
  );
}

function InlineBagSplitEditor({
  bags,
  compartments,
  mode,
  splits,
  onModeChange,
  onSplitsChange,
}: {
  bags: BagRow[];
  compartments: CompartmentRow[];
  mode: 'none' | 'single' | 'split';
  splits: Array<{ bagId: string; compartmentId: string | null; quantity: number }>;
  onModeChange: (m: 'none' | 'single' | 'split') => void;
  onSplitsChange: (next: Array<{ bagId: string; compartmentId: string | null; quantity: number }>) => void;
}) {
  if (bags.length === 0) {
    return (
      <p className="text-[11px] text-[var(--text-muted)]">
        Tip: Create bags in Luggage &amp; Compartments to assign or split items while adding them.
      </p>
    );
  }
  return (
    <div className="space-y-2 pt-1 border-t border-[var(--border-subtle)]">
      <label className="block text-xs font-semibold">Bag &amp; Compartment Assignment</label>
      <select
        value={mode}
        onChange={(e) => {
          const nextM = e.target.value as 'none' | 'single' | 'split';
          onModeChange(nextM);
          if (nextM !== 'none' && splits.length === 0) {
            onSplitsChange([{ bagId: bags[0].id, compartmentId: null, quantity: 1 }]);
          }
        }}
        className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-1.5 text-xs"
      >
        <option value="none">Assign later</option>
        <option value="single">Assign to one Bag &amp; Compartment</option>
        <option value="split">Split across multiple Bags / Compartments</option>
      </select>

      {mode !== 'none' && (
        <div className="space-y-2">
          {(mode === 'single' ? splits.slice(0, 1) : splits).map((s, idx) => {
            const comps = compartments.filter((c) => c.bagId === s.bagId);
            return (
              <div key={idx} className="grid grid-cols-12 gap-1.5 items-center">
                <select
                  value={s.bagId}
                  onChange={(e) => {
                    const next = [...splits];
                    next[idx] = { ...next[idx], bagId: e.target.value, compartmentId: null };
                    onSplitsChange(next);
                  }}
                  className="col-span-5 rounded-lg border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-2 py-1 text-xs"
                >
                  {bags.map((b) => <option key={b.id} value={b.id}>{b.name}</option>)}
                </select>
                <select
                  value={s.compartmentId ?? ''}
                  onChange={(e) => {
                    const next = [...splits];
                    next[idx] = { ...next[idx], compartmentId: e.target.value || null };
                    onSplitsChange(next);
                  }}
                  className="col-span-4 rounded-lg border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-2 py-1 text-xs"
                >
                  <option value="">General</option>
                  {comps.map((c) => <option key={c.id} value={c.id}>{c.name}</option>)}
                </select>
                {mode === 'split' ? (
                  <>
                    <input
                      type="number"
                      step="any"
                      value={s.quantity}
                      onChange={(e) => {
                        const next = [...splits];
                        next[idx] = { ...next[idx], quantity: Number(e.target.value) || 1 };
                        onSplitsChange(next);
                      }}
                      className="col-span-2 rounded-lg border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-2 py-1 text-xs"
                    />
                    {splits.length > 1 && (
                      <button
                        type="button"
                        onClick={() => onSplitsChange(splits.filter((_, j) => j !== idx))}
                        className="col-span-1 text-xs text-red-400"
                      >
                        ×
                      </button>
                    )}
                  </>
                ) : (
                  <span className="col-span-3 text-[11px] text-[var(--text-muted)] text-center">Full qty</span>
                )}
              </div>
            );
          })}
          {mode === 'split' && (
            <button
              type="button"
              onClick={() => onSplitsChange([...splits, { bagId: bags[0].id, compartmentId: null, quantity: 1 }])}
              className="text-[11px] text-sky-400 font-semibold hover:underline"
            >
              + Add Bag Split
            </button>
          )}
        </div>
      )}
    </div>
  );
}

function AddPackingItemModal({
  bags,
  compartments,
  onClose,
  onSave,
}: {
  bags: BagRow[];
  compartments: CompartmentRow[];
  onClose: () => void;
  onSave: (payload: {
    name: string;
    quantity: number;
    unit: string;
    priority: string;
    itemType: string;
    returnRequirement: string;
    splits: Array<{ bagId: string; compartmentId: string | null; quantity: number }>;
  }) => Promise<void>;
}) {
  const [name, setName] = useState('');
  const [quantity, setQuantity] = useState('1');
  const [unit, setUnit] = useState('pieces');
  const [priority, setPriority] = useState('normal');
  const [itemType, setItemType] = useState('reusable');
  const [returnRequirement, setReturnRequirement] = useState('must_return');
  const [bagMode, setBagMode] = useState<'none' | 'single' | 'split'>('none');
  const [splits, setSplits] = useState<Array<{ bagId: string; compartmentId: string | null; quantity: number }>>(
    bags.length > 0 ? [{ bagId: bags[0].id, compartmentId: null, quantity: 1 }] : [],
  );

  return (
    <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4">
      <div className="w-full max-w-lg rounded-2xl border border-[var(--border-subtle)] bg-[var(--bg-surface)] p-5 space-y-3 max-h-[90vh] overflow-y-auto">
        <h3 className="font-bold text-lg">Add Packing Item</h3>
        <input value={name} onChange={(e) => setName(e.target.value)} placeholder="Item name *" className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-sm" />
        <div className="grid grid-cols-2 gap-2">
          <input type="number" step="any" value={quantity} onChange={(e) => setQuantity(e.target.value)} placeholder="Qty" className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-xs" />
          <select value={unit} onChange={(e) => setUnit(e.target.value)} className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-xs">
            {UNITS.map((u) => <option key={u} value={u}>{u}</option>)}
          </select>
        </div>
        <div className="grid grid-cols-2 gap-2">
          <select value={priority} onChange={(e) => setPriority(e.target.value)} className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-xs">
            <option value="essential">Essential</option>
            <option value="normal">Normal</option>
            <option value="optional">Optional</option>
          </select>
          <select
            value={itemType}
            onChange={(e) => {
              setItemType(e.target.value);
              if (e.target.value !== 'reusable') setReturnRequirement('not_required');
            }}
            className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-xs"
          >
            <option value="reusable">Reusable</option>
            <option value="consumable">Consumable</option>
            <option value="disposable">Disposable</option>
          </select>
        </div>
        <select value={returnRequirement} onChange={(e) => setReturnRequirement(e.target.value)} className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-xs">
          <option value="must_return">Must return home</option>
          <option value="optional">Optional return</option>
          <option value="not_required">Not required (consume/discard)</option>
        </select>

        <InlineBagSplitEditor
          bags={bags}
          compartments={compartments}
          mode={bagMode}
          splits={splits}
          onModeChange={setBagMode}
          onSplitsChange={setSplits}
        />

        <div className="flex justify-end gap-2 pt-2">
          <button onClick={onClose} className="px-3 py-1.5 text-xs rounded-lg border border-[var(--border-subtle)]">Cancel</button>
          <button
            onClick={() => {
              if (!name.trim()) return;
              const q = Number(quantity) || 1;
              const finalSplits =
                bagMode === 'none'
                  ? []
                  : bagMode === 'single'
                    ? [{ ...splits[0], quantity: q }]
                    : splits;
              onSave({ name: name.trim(), quantity: q, unit, priority, itemType, returnRequirement, splits: finalSplits });
            }}
            className="px-4 py-1.5 text-xs rounded-lg bg-sky-500 text-slate-950 font-semibold"
          >
            Add Item
          </button>
        </div>
      </div>
    </div>
  );
}

function AcquireItemModal({
  currency,
  bags,
  compartments,
  onClose,
  onSave,
}: {
  currency: string;
  bags: BagRow[];
  compartments: CompartmentRow[];
  onClose: () => void;
  onSave: (payload: Record<string, unknown>) => Promise<void>;
}) {
  const [name, setName] = useState('');
  const [source, setSource] = useState('purchased');
  const [quantity, setQuantity] = useState('1');
  const [unit, setUnit] = useState('pieces');
  const [price, setPrice] = useState('');
  const [returnRequirement, setReturnRequirement] = useState('must_return');
  const [recordExpense, setRecordExpense] = useState(true);
  const [bagMode, setBagMode] = useState<'none' | 'single' | 'split'>('none');
  const [splits, setSplits] = useState<Array<{ bagId: string; compartmentId: string | null; quantity: number }>>(
    bags.length > 0 ? [{ bagId: bags[0].id, compartmentId: null, quantity: 1 }] : [],
  );

  return (
    <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4">
      <div className="w-full max-w-lg rounded-2xl border border-[var(--border-subtle)] bg-[var(--bg-surface)] p-5 space-y-3 max-h-[90vh] overflow-y-auto">
        <h3 className="font-bold text-lg">Acquired On-the-Go</h3>
        <input value={name} onChange={(e) => setName(e.target.value)} placeholder="Item name *" className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-sm" />
        <select value={source} onChange={(e) => setSource(e.target.value)} className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-sm">
          {ACQUISITION_SOURCES.map((s) => <option key={s.key} value={s.key}>{s.label}</option>)}
        </select>
        <div className="grid grid-cols-3 gap-2">
          <input type="number" step="any" value={quantity} onChange={(e) => setQuantity(e.target.value)} placeholder="Qty" className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-xs" />
          <select value={unit} onChange={(e) => setUnit(e.target.value)} className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-xs">
            {UNITS.map((u) => <option key={u} value={u}>{u}</option>)}
          </select>
          <input type="number" step="any" value={price} onChange={(e) => setPrice(e.target.value)} placeholder={`Price (${currency})`} className="rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-xs" />
        </div>
        <select value={returnRequirement} onChange={(e) => setReturnRequirement(e.target.value)} className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] px-3 py-2 text-xs">
          <option value="must_return">Must bring back home</option>
          <option value="optional">Optional return</option>
          <option value="not_required">Not required (consume/discard)</option>
        </select>
        <InlineBagSplitEditor
          bags={bags}
          compartments={compartments}
          mode={bagMode}
          splits={splits}
          onModeChange={setBagMode}
          onSplitsChange={setSplits}
        />
        <label className="flex items-center gap-2 text-xs">
          <input type="checkbox" checked={recordExpense} onChange={(e) => setRecordExpense(e.target.checked)} />
          Automatically add to trip expenses
        </label>
        <div className="flex justify-end gap-2 pt-2">
          <button onClick={onClose} className="px-3 py-1.5 text-xs rounded-lg border border-[var(--border-subtle)]">Cancel</button>
          <button
            onClick={() => {
              if (!name.trim()) return;
              const q = Number(quantity) || 1;
              const finalSplits =
                bagMode === 'none'
                  ? []
                  : bagMode === 'single'
                    ? [{ ...splits[0], quantity: q }]
                    : splits;
              onSave({ name: name.trim(), source, quantity: q, unit, purchasePrice: price ? Number(price) : null, currency, returnRequirement, recordExpense, splits: finalSplits });
            }}
            className="px-4 py-1.5 text-xs rounded-lg bg-sky-500 text-slate-950 font-semibold"
          >
            Save Item
          </button>
        </div>
      </div>
    </div>
  );
}

function BulkPasteModal({
  onClose,
  onSubmit,
}: {
  onClose: () => void;
  onSubmit: (items: Array<{ name: string; quantity: number; unit: string; categoryId: string }>) => Promise<void>;
}) {
  const [text, setText] = useState('');
  const parsed = useMemo(() => {
    return text
      .split(/\r?\n/)
      .map((l) => l.trim())
      .filter(Boolean)
      .map((line) => {
        const m = line.match(/^(\d+(?:\.\d+)?)\s*(?:x\s*)?(?:(pieces|pairs|packets|bottles|kg|g|ml|l|sets)\s+(?:of\s+)?)?(.+)$/i);
        if (m) {
          return { name: m[3].trim(), quantity: Number(m[1]) || 1, unit: m[2]?.toLowerCase() ?? 'pieces', categoryId: DEFAULT_CATEGORIES[17].id };
        }
        return { name: line, quantity: 1, unit: 'pieces', categoryId: DEFAULT_CATEGORIES[17].id };
      });
  }, [text]);

  return (
    <div className="fixed inset-0 z-50 bg-black/60 flex items-center justify-center p-4">
      <div className="w-full max-w-md rounded-2xl border border-[var(--border-subtle)] bg-[var(--bg-surface)] p-5 space-y-3">
        <h3 className="font-bold text-lg">Bulk Paste Packing Items</h3>
        <textarea rows={6} value={text} onChange={(e) => setText(e.target.value)} placeholder={'3 T-shirts\n2 pairs of jeans\n1 power bank\n5 pairs of socks'} className="w-full rounded-xl border border-[var(--border-subtle)] bg-[var(--bg-elevated)] p-3 text-xs" />
        <p className="text-xs text-[var(--text-muted)]">Detected {parsed.length} item(s).</p>
        <div className="flex justify-end gap-2">
          <button onClick={onClose} className="px-3 py-1.5 text-xs rounded-lg border border-[var(--border-subtle)]">Cancel</button>
          <button disabled={parsed.length === 0} onClick={() => onSubmit(parsed)} className="px-4 py-1.5 text-xs rounded-lg bg-sky-500 text-slate-950 font-semibold disabled:opacity-50">
            Add {parsed.length} Items
          </button>
        </div>
      </div>
    </div>
  );
}
