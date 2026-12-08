import styles from './session.module.css';

export function SessionPanel({ children, television = false, notice }) {
  return <section className={television ? styles.television : styles.mobile} data-session-panel>
    {children}
    {notice && <p role="status">{notice}</p>}
  </section>;
}

export function ScreenNotice({ children }) {
  return children ? <p className={styles.notice} role="status">{children}</p> : null;
}
