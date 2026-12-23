// The address inside a Roma Live QR code. The app in the App Store opens /pay/<code> only on the bank's old name, so on the
// live site the code keeps it: with the app it opens there, without it nginx sends the browser on to bank.munister.com.
// Once the version that knows the new name has reached everyone, this can become location.origin.
export const payOrigin = () => location.hostname === 'bank.munister.com' ? 'https://bank.munister.com.ua' : location.origin;
