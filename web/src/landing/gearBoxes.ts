// Where each thing of Lupo's wardrobe sits on him: left, top, width, height in percent. Written by scripts/lupo/gear.py.
export const GEAR = {
  scarf: [29.58333, 59.58333, 35.83333, 31.84524],
  boater: [26.30952, 15.83333, 37.08333, 11.96429],
  phones: [15.95238, 19.22619, 63.9881, 33.92857],
  glasses: [22.44048, 33.09524, 46.54762, 19.10714],
  bow: [33.86905, 63.33333, 26.90476, 13.86905],
  medal: [35.29762, 63.80952, 24.16667, 27.97619],
  chef: [28.57143, 4.40476, 28.15476, 23.69048],
  wreath: [18.69048, 20.77381, 52.67857, 14.10714],
};
export type Gear = keyof typeof GEAR;
