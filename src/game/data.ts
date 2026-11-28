import balanceJson from '../../data/balance.json';
import piezasJson from '../../data/piezas.json';
import equipoJson from '../../data/equipo.json';
import zombiesJson from '../../data/zombies.json';
import lugaresJson from '../../data/lugares.json';
import mapaJson from '../../data/mapa.json';
import personajesJson from '../../data/personajes.json';

export const GAME_DATA = {
  balance: balanceJson,
  piezas: piezasJson,
  equipo: equipoJson,
  zombies: zombiesJson,
  lugares: lugaresJson,
  mapa: mapaJson,
  personajes: personajesJson,
} as const;
