import { useEffect, useState } from 'react';

export function useAnswerClock(view) {
  const deadline = Date.parse(view?.answer_demo?.deadline);
  const serverTime = Date.parse(view?.server_time);
  const anchor = view?.clockAnchor;
  const [now, setNow] = useState(() => performance.now());
  const isOpen = view?.answer_demo?.status === 'answering';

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
