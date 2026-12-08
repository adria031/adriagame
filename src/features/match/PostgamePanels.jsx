import { HostFinal, MobileFinal } from '../../ui/components/FinalPanels.jsx';
import { useEffect, useRef, useState } from 'react';
import { roomRpc } from '../../lib/supabase/lobby.js';

export function HostPostgamePanel({ view, client, onRefresh, motion }) {
  const ballot = view.postgame;
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(null);
  const performing = useRef(false);

  async function action(name) {
    if (performing.current) return;
    performing.current = true;
    setBusy(true);
    setError(null);
    try {
      const operation = name === 'open' ? 'postgame_ballot_open'
        : name === 'continue' ? 'postgame_continue' : 'postgame_ballot_advance';
      await roomRpc(client, operation, { p_game_id: view.game.id });
      await onRefresh();
    } catch (failure) {
      setError(failure);
    } finally {
      performing.current = false;
      setBusy(false);
    }
  }

  useEffect(() => {
    if (!ballot?.available || !['open', 'runoff'].includes(ballot.status)) return;
    const timer = setInterval(() => {
      if (ballot.votes_cast >= ballot.eligible || Date.now() >= Date.parse(ballot.deadline)) void action('advance');
    }, 700);
    return () => clearInterval(timer);
  // Actions are serialized by a ref and the database. Refresh rebinds each cycle.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ballot?.available, ballot?.status, ballot?.deadline, ballot?.round, ballot?.votes_cast, ballot?.eligible, view.game.id]);

  useEffect(() => {
    if (ballot?.available) return;
    const timeout = setTimeout(() => void action('open'), 8000);
    return () => clearTimeout(timeout);
  // Only trigger once per game and availability change.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ballot?.available, view.game.id]);

  useEffect(() => {
    if (ballot?.status !== 'resolved' || !['rematch','championship'].includes(ballot.winner)) return;
    const timeout = setTimeout(() => void action('continue'), 6000);
    return () => clearTimeout(timeout);
  // The host calls this once when the server has resolved the family vote.
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ballot?.status, ballot?.winner, view.game.id]);

  return <HostFinal {...{ballot, busy, error, action, motion}} />;
}

export function PlayerPostgamePanel({ view, client, onRefresh }) {
  const ballot = view.postgame;
  const [busy, setBusy] = useState(false);
  const [accepted, setAccepted] = useState(null);
  const [error, setError] = useState(null);
  const submitting = useRef(false);

  useEffect(() => { setAccepted(null); }, [view.game.id, ballot?.round]);

  async function vote(choice) {
    if (submitting.current || ballot?.my_vote || accepted) return;
    submitting.current = true;
    setBusy(true);
    setError(null);
    try {
      await roomRpc(client, 'postgame_ballot_cast', { p_game_id: view.game.id, p_choice: choice });
      setAccepted(choice);
      await onRefresh();
    } catch (failure) {
      setError(failure);
      await onRefresh();
    } finally {
      submitting.current = false;
      setBusy(false);
    }
  }

  return <MobileFinal {...{ballot, busy, error, accepted, vote}} />;
}
