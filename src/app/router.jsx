import { createBrowserRouter } from 'react-router-dom';
import { HostLobby } from '../features/lobby/HostLobby.jsx';
import { PlayerEntry } from '../features/player/PlayerEntry.jsx';

export const router = createBrowserRouter([
  { path: '/', element: <HostLobby /> },
  { path: '/host/:code', element: <HostLobby /> },
  { path: '/play/:code', element: <PlayerEntry /> },
]);
