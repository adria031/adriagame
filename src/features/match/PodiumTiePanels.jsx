import { HostTie, MobileTie } from '../../ui/components/TiePanels.jsx';
import { useEffect, useRef, useState } from 'react';
import { roomRpc } from '../../lib/supabase/lobby.js';

export function HostPodiumTiePanel({ view, client, onRefresh, motion }) {
  const tie = view.podium;
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(null);
  const inFlight = useRef(false);

  async function action(operation) {
    if (inFlight.current) return;
    inFlight.current = true;
    setBusy(true);
    setError(null);
    try {
      await roomRpc(client, operation === 'open' ? 'podium_tie_open' : 'podium_tie_advance', {
        p_game_id: view.game.id,
      });
      await onRefresh();
    } catch (failure) {
      setError(failure);
    } finally {
      inFlight.current = false;
      setBusy(false);
    }
  }

  useEffect(() => {
    if (!tie?.required || tie.available) return;
    const timeout = setTimeout(() => void action('open'), 1200);
    return () => clearTimeout(timeout);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tie?.required, tie?.available, view.game.id]);

  useEffect(() => {
    if (!tie?.available || tie.phase === 'resolved') return;
    // The host drives timed transitions; the server controls all eligibility and results.
    const interval = setInterval(() => void action('advance'), 2500);
    return () => clearInterval(interval);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tie?.available, tie?.phase, tie?.turn, view.game.id]);

  return <HostTie {...{tie, busy, error, action, motion}} />;
}

export function PlayerPodiumTiePanel({ view, client, onRefresh }) {
  const tie = view.podium;
  const [draft, setDraft] = useState('');
  const [accepted, setAccepted] = useState(false);
  const [voted, setVoted] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState(null);
  const sending = useRef(false);

  useEffect(() => {
    setDraft('');
    setAccepted(false);
    setVoted(false);
    setError(null);
  }, [view.game.id, tie?.turn]);

  async function submit(rpc, args) {
    if (sending.current) return;
    sending.current = true;
    setBusy(true);
    setError(null);
    try {
      await roomRpc(client, rpc, { p_game_id: view.game.id, p_turn: tie.turn, ...args });
      if (rpc === 'podium_tie_submit') setAccepted(true);
      else setVoted(true);
      await onRefresh();
    } catch (failure) {
      setError(failure);
      await onRefresh();
    } finally {
      sending.current = false;
      setBusy(false);
    }
  }

  return <MobileTie {...{tie, busy, error, draft, setDraft, accepted, voted, submit}} />;
}
