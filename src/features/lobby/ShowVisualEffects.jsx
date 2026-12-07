import { visualCue, sparklePosition } from './showVisualPlan.js';
import './showVisualEffects.css';

/**
 * Visual only: overlays never receive events or hide the game.
 * Changing cueKey replays a moment once when the authoritative phase changes.
 */
export function ShowVisualEffects({ scene, cueKey }) {
  const cue = visualCue(scene);
  return <div key={cueKey ?? scene} className="show-visual-effects"
    data-rim={cue.rim} data-beams={cue.beams || undefined}
    aria-hidden="true">
    {cue.beams && <div className="show-fx-beams"><i /><i /><i /></div>}
    {cue.flash && <span className="show-fx-flash" />}
    {cue.confetti > 0 && <div className="show-fx-confetti">
      {Array.from({ length:cue.confetti }, (_,index) => {
        const pos = sparklePosition(index);
        return <i key={index} style={{
          '--fx-x':pos.left, '--fx-delay':pos.delay, '--fx-duration':pos.duration,
        }}/>;
      })}
    </div>}
  </div>;
}
