// Accept local (09xxxxxxxx / 9xxxxxxxx) and international (+251...) forms.
export const normalizePhone = (raw) => {
  let phone = String(raw || '').replace(/[\s\-()]/g, '');
  if (phone.startsWith('+251')) phone = phone.slice(4);
  else if (phone.startsWith('251') && phone.length > 9) phone = phone.slice(3);
  if (!phone || phone.startsWith('0')) return phone;
  return phone.length === 9 ? `0${phone}` : phone;
};
