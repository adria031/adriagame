import { useEffect, useState } from 'react';

export function useAnswerClock(view, phase = view?.answer_demo) {
  const deadline = Date.parse(phase?.deadline);
  const serverTime = Date.parse(view?.server_time);
  const anchor = view?.clockAnchor;
  const [now, setNow] = useState(() => performance.now());
  const isOpen = phase?.status === 'answering' || phase?.status === 'voting';

  useEffect(() => {
    if (!isOpen || !Number.isFinite(deadline)) return;
    const interval = setInterval(() => setNow(performance.now()), 200);
    return () => clearInterval(interval);
  }, [deadline, isOpen]);

  if (!isOpen || !Number.isFinite(deadline) || !Number.isFinite(serverTime) || !Number.isFinite(anchor)) {
    return null;
  }

  return Math.max(0, Math.ceil((deadline - serverTime - Math.max(0, now - anchor)) / 1000));
}
