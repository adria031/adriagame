export const ADULT_NOTICE = 'Humor negro · Solo adultos';

export function AdultNotice({ accepted, onChange }) {
  return (
    <fieldset className="adult-notice">
      <legend>{ADULT_NOTICE}</legend>
      <label>
        <input type="checkbox" checked={accepted} onChange={(event) => onChange(event.target.checked)} />
        Soy mayor de 18 años y quiero participar.
      </label>
    </fieldset>
  );
}
