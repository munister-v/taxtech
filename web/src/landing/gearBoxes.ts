// Where each thing of Lupo's wardrobe sits on him: left, top, width, height in percent. Written by scripts/lupo/gear.py.
export const GEAR = {
  scarf: [29.53869, 59.59821, 35.9375, 31.84524],
  boater: [26.78571, 15.02976, 36.90476, 12.87202],
  phones: [15.625, 18.89881, 64.36012, 33.92857],
  glasses: [23.13988, 31.47321, 46.05655, 19.04762],
  bow: [33.85417, 63.31845, 26.93452, 13.91369],
  medal: [35.26786, 63.76488, 24.18155, 28.0506],
  chef: [29.09226, 4.31548, 28.0506, 23.4375],
  wreath: [18.97321, 20.3869, 52.97619, 12.87202],
};
export type Gear = keyof typeof GEAR;
