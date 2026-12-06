import { createBrowserRouter } from 'react-router-dom';
import { GameRoute } from '../features/game/GameRoute.jsx';

export const router = createBrowserRouter([
  { path: '/', element: <GameRoute /> },
]);
